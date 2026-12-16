// SPDX-License-Identifier: GPL-2.0-or-later
//! The Dictionary tab (SPECS 7.4). Owns a `Dictionary` (core) that is stored as one JSON file
//! under the user's XDG data directory and written atomically after every change, so there is
//! no unsaved state to lose. Import shows a preview and asks before touching existing entries.
//! All GTK calls run on the main thread; file I/O is synchronous and bounded.

const std = @import("std");
const gio = @import("gio2");
const glib = @import("glib2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const reio = @import("reio_core");
const files = @import("files");
const i18n = @import("i18n");
const tr = i18n.tr;
const dict = reio.dictionary;

const Pending = enum { none, import, export_json };

pub const DictionaryView = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    window: *gtk.Window,
    /// Where the dictionary is stored (borrowed); null when no home directory is known.
    store_path: ?[]const u8 = null,

    d: dict.Dictionary = undefined,
    /// Set when the store exists but could not be read: it is never overwritten.
    protect: bool = false,
    /// Dictionary indexes of the rows currently listed.
    shown: []usize = &.{},
    selected: ?usize = null,
    updating: bool = false,
    pending: Pending = .none,
    /// Incoming file waiting for the user's decision (import preview).
    incoming: ?dict.Dictionary = null,
    plan: []dict.PlanItem = &.{},

    search: *gtk.SearchEntry = undefined,
    list: *gtk.ListBox = undefined,
    count: *gtk.Label = undefined,
    headword: *gtk.Entry = undefined,
    language: *gtk.Entry = undefined,
    prons: *gtk.TextView = undefined,
    gloss: *gtk.Entry = undefined,
    notes: *gtk.TextView = undefined,
    source: *gtk.Entry = undefined,
    status: *gtk.Label = undefined,
    save_btn: *gtk.Button = undefined,
    delete_btn: *gtk.Button = undefined,

    pub fn build(self: *DictionaryView) *gtk.Box {
        self.d = dict.Dictionary.init(self.gpa);
        const root = gtk.Box.new(.vertical, 6);
        const rw = root.as(gtk.Widget);
        rw.setMarginTop(6);
        rw.setMarginBottom(6);
        rw.setMarginStart(6);
        rw.setMarginEnd(6);

        const bar = gtk.Box.new(.horizontal, 6);
        self.search = gtk.SearchEntry.new();
        self.search.as(gtk.Widget).setHexpand(1);
        self.search.setPlaceholderText(tr("search headword, language, pronunciation, gloss, notes, source").ptr);
        _ = gtk.SearchEntry.signals.search_changed.connect(self.search, *DictionaryView, &onSearch, self, .{});
        bar.append(self.search.as(gtk.Widget));
        _ = self.button(bar, tr("Import…"), tr("Import entries from a dictionary file; you see a preview first"), &onImport);
        _ = self.button(bar, tr("Export…"), tr("Write every entry to a dictionary file (a backup)"), &onExport);
        root.append(bar.as(gtk.Widget));

        const split = gtk.Paned.new(.horizontal);
        split.as(gtk.Widget).setVexpand(1);

        const left = gtk.Box.new(.vertical, 4);
        self.list = gtk.ListBox.new();
        self.list.setSelectionMode(.single);
        _ = gtk.ListBox.signals.row_selected.connect(self.list, *DictionaryView, &onRowSelected, self, .{});
        const sc = gtk.ScrolledWindow.new();
        sc.setChild(self.list.as(gtk.Widget));
        sc.as(gtk.Widget).setVexpand(1);
        sc.as(gtk.Widget).setSizeRequest(260, -1);
        left.append(sc.as(gtk.Widget));
        self.count = gtk.Label.new("");
        self.count.setXalign(0);
        left.append(self.count.as(gtk.Widget));
        split.setStartChild(left.as(gtk.Widget));

        const form = gtk.Box.new(.vertical, 4);
        self.headword = self.field(form, tr("Headword"));
        self.language = self.field(form, tr("Language (your own tag, e.g. the language name)"));
        self.prons = self.area(form, tr("Pronunciations, one per line as \"ipa: …\", \"reio: …\" or \"other: …\""), 90, true);
        self.gloss = self.field(form, tr("Gloss"));
        self.notes = self.area(form, tr("Notes"), 70, false);
        self.source = self.field(form, tr("Source (where this entry comes from)"));
        const fb = gtk.Box.new(.horizontal, 6);
        _ = self.button(fb, tr("New"), tr("Clear the form to write a new entry"), &onNew);
        self.save_btn = self.button(fb, tr("Save entry"), tr("Add the entry, or update the selected one"), &onSaveEntry);
        self.delete_btn = self.button(fb, tr("Delete entry"), tr("Delete the selected entry"), &onDelete);
        _ = self.button(fb, tr("Copy to new"), tr("Keep the form's contents but save them as a new entry of your own"), &onCopy);
        form.append(fb.as(gtk.Widget));
        split.setEndChild(form.as(gtk.Widget));
        root.append(split.as(gtk.Widget));

        self.status = gtk.Label.new(tr("Entries are your own data; nothing is supplied or checked against any language.").ptr);
        self.status.setXalign(0);
        self.status.setWrap(1);
        root.append(self.status.as(gtk.Widget));

        self.loadStore();
        self.refresh();
        return root;
    }

    pub fn deinit(self: *DictionaryView) void {
        self.gpa.free(self.shown);
        self.gpa.free(self.plan);
        if (self.incoming) |*i| i.deinit();
        self.d.deinit();
    }

    fn button(self: *DictionaryView, box: *gtk.Box, label: [:0]const u8, tip: [:0]const u8, cb: *const fn (*gtk.Button, *DictionaryView) callconv(.c) void) *gtk.Button {
        const b = gtk.Button.newWithLabel(label.ptr);
        b.as(gtk.Widget).setTooltipText(tip.ptr);
        _ = gtk.Button.signals.clicked.connect(b, *DictionaryView, cb, self, .{});
        box.append(b.as(gtk.Widget));
        return b;
    }

    fn field(_: *DictionaryView, box: *gtk.Box, label: [:0]const u8) *gtk.Entry {
        const l = gtk.Label.new(label.ptr);
        l.setXalign(0);
        box.append(l.as(gtk.Widget));
        const e = gtk.Entry.new();
        e.as(gtk.Widget).setHexpand(1);
        box.append(e.as(gtk.Widget));
        return e;
    }

    fn area(_: *DictionaryView, box: *gtk.Box, label: [:0]const u8, height: c_int, reio_font: bool) *gtk.TextView {
        const l = gtk.Label.new(label.ptr);
        l.setXalign(0);
        l.setWrap(1);
        box.append(l.as(gtk.Widget));
        const tv = gtk.TextView.new();
        tv.setWrapMode(.word_char);
        // Tab must move focus out of the box, not insert a tab character.
        tv.setAcceptsTab(0);
        if (reio_font) tv.as(gtk.Widget).addCssClass("reio-glyph-area");
        const sc = gtk.ScrolledWindow.new();
        sc.setChild(tv.as(gtk.Widget));
        sc.setHasFrame(1);
        sc.as(gtk.Widget).setSizeRequest(-1, height);
        sc.as(gtk.Widget).setHexpand(1);
        box.append(sc.as(gtk.Widget));
        return tv;
    }

    // ---- storage ----

    fn loadStore(self: *DictionaryView) void {
        const p = self.store_path orelse {
            self.setStatus(tr("No home directory found: changes cannot be stored. Use Export to keep them."));
            return;
        };
        const bytes = files.readAll(self.gpa, self.io, p) catch |e| {
            if (e == error.FileNotFound) return; // first run: empty dictionary
            self.protect = true;
            var buf: [1200]u8 = undefined;
            self.setStatus(i18n.fmt(&buf, tr("Cannot read {path}: {err}. It will not be overwritten, so changes are not stored; use Export to keep them."), .{ .path = p, .err = @errorName(e) }));
            return;
        };
        defer self.gpa.free(bytes);
        var diag: dict.Diagnostic = .{};
        const loaded = dict.fromJson(self.gpa, bytes, &diag) catch |e| {
            self.protect = true;
            var buf: [1200]u8 = undefined;
            self.setStatus(i18n.fmt(&buf, tr("{path} is not a usable dictionary ({err}, entry {entry}). It will not be overwritten, so changes are not stored; use Export to keep them."), .{ .path = p, .err = @errorName(e), .entry = diag.entry }));
            return;
        };
        self.d.deinit();
        self.d = loaded;
    }

    /// Writes the whole dictionary atomically. Returns false (and says why) on failure.
    fn persist(self: *DictionaryView) bool {
        const p = self.store_path orelse return false;
        if (self.protect) return false;
        const json = dict.toJson(self.gpa, &self.d) catch {
            self.setStatus(tr("Out of memory while saving the dictionary."));
            return false;
        };
        defer self.gpa.free(json);
        if (std.fs.path.dirname(p)) |dir| std.Io.Dir.cwd().createDirPath(self.io, dir) catch {};
        files.writeAtomic(self.io, p, json) catch |e| {
            var buf: [1200]u8 = undefined;
            self.setStatus(i18n.fmt(&buf, tr("Not stored: {err} ({path}). The entry is still in this window; use Export to keep it."), .{ .err = @errorName(e), .path = p }));
            return false;
        };
        self.d.dirty = false;
        return true;
    }

    // ---- list ----

    fn setStatus(self: *DictionaryView, text: []const u8) void {
        var buf: [1400]u8 = undefined;
        const z = fmtZ(&buf, "{s}", .{text}) orelse "…";
        self.status.setText(z.ptr);
    }

    fn refresh(self: *DictionaryView) void {
        self.updating = true;
        defer self.updating = false;
        const q = std.mem.span(self.search.as(gtk.Editable).getText());
        self.gpa.free(self.shown);
        self.shown = self.d.search(self.gpa, q) catch &.{};
        self.list.removeAll();
        var sel_row: ?*gtk.ListBoxRow = null;
        for (self.shown, 0..) |idx, i| {
            const e = self.d.entries.items[idx];
            var buf: [2200]u8 = undefined;
            const text = fmtOr(&buf, tr("(too long to show)"), "{s}  ·  {s}{s}", .{ e.headword, e.language, if (e.origin == .imported) tr("  [imported]") else "" });
            const lab = gtk.Label.new(text.ptr);
            lab.setXalign(0);
            self.list.append(lab.as(gtk.Widget));
            if (self.selected == idx) sel_row = self.list.getRowAtIndex(@intCast(i));
        }
        if (sel_row) |r| self.list.selectRow(r);
        var cb: [192]u8 = undefined;
        self.count.setText(i18n.fmt(&cb, tr("{shown} of {total} entries"), .{ .shown = self.shown.len, .total = self.d.entries.items.len }).ptr);
    }

    fn onSearch(_: *gtk.SearchEntry, self: *DictionaryView) callconv(.c) void {
        self.refresh();
    }

    fn onRowSelected(_: *gtk.ListBox, row: ?*gtk.ListBoxRow, self: *DictionaryView) callconv(.c) void {
        if (self.updating) return;
        const r = row orelse return;
        const i: usize = @intCast(r.getIndex());
        if (i >= self.shown.len) return;
        self.selected = self.shown[i];
        self.showEntry(self.selected.?);
    }

    fn setText(tv: *gtk.TextView, text: []const u8, gpa: std.mem.Allocator) void {
        const z = gpa.dupeSentinel(u8, text, 0) catch return;
        defer gpa.free(z);
        tv.getBuffer().setText(z.ptr, -1);
    }

    fn getText(self: *DictionaryView, tv: *gtk.TextView, arena: std.mem.Allocator) ![]const u8 {
        _ = self;
        const b = tv.getBuffer();
        var s: gtk.TextIter = std.mem.zeroes(gtk.TextIter);
        var e: gtk.TextIter = std.mem.zeroes(gtk.TextIter);
        b.getStartIter(&s);
        b.getEndIter(&e);
        const c = b.getText(&s, &e, 0);
        defer glib.free(c);
        return arena.dupe(u8, std.mem.span(c));
    }

    fn setEntryText(self: *DictionaryView, e: *gtk.Entry, text: []const u8) void {
        const z = self.gpa.dupeSentinel(u8, text, 0) catch return;
        defer self.gpa.free(z);
        e.as(gtk.Editable).setText(z.ptr);
    }

    /// Fills the form from entry `idx`. Imported entries are shown read-only.
    fn showEntry(self: *DictionaryView, idx: usize) void {
        const e = self.d.entries.items[idx];
        self.setEntryText(self.headword, e.headword);
        self.setEntryText(self.language, e.language);
        self.setEntryText(self.gloss, e.gloss);
        self.setEntryText(self.source, e.source);
        setText(self.notes, e.notes, self.gpa);
        var w: std.Io.Writer.Allocating = .init(self.gpa);
        defer w.deinit();
        for (e.pronunciations) |p| w.writer.print("{s}: {s}\n", .{ @tagName(p.system), p.text }) catch {};
        setText(self.prons, w.written(), self.gpa);
        const editable = e.origin == .user;
        self.save_btn.as(gtk.Widget).setSensitive(@intFromBool(editable));
        self.delete_btn.as(gtk.Widget).setSensitive(@intFromBool(editable));
        self.setStatus(if (editable) tr("Your entry.") else tr("Imported entry: read-only. Use Copy to new to make your own editable version."));
    }

    // ---- editing ----

    fn onNew(_: *gtk.Button, self: *DictionaryView) callconv(.c) void {
        self.selected = null;
        self.list.unselectAll();
        self.setEntryText(self.headword, "");
        self.setEntryText(self.language, "");
        self.setEntryText(self.gloss, "");
        self.setEntryText(self.source, "");
        setText(self.notes, "", self.gpa);
        setText(self.prons, "", self.gpa);
        self.save_btn.as(gtk.Widget).setSensitive(1);
        self.delete_btn.as(gtk.Widget).setSensitive(1);
        self.setStatus(tr("New entry."));
        _ = self.headword.as(gtk.Widget).grabFocus();
    }

    fn onCopy(_: *gtk.Button, self: *DictionaryView) callconv(.c) void {
        self.selected = null;
        self.list.unselectAll();
        self.save_btn.as(gtk.Widget).setSensitive(1);
        self.delete_btn.as(gtk.Widget).setSensitive(1);
        self.setStatus(tr("Copied into the form. Change the headword or language, then Save entry (the same headword and language as an existing entry is refused)."));
    }

    /// Reads the form into an input. Strings live in `arena`. On a bad pronunciation line sets
    /// the status and returns null.
    fn readForm(self: *DictionaryView, arena: std.mem.Allocator) ?dict.EntryInput {
        const hw = arena.dupe(u8, std.mem.span(self.headword.as(gtk.Editable).getText())) catch return null;
        const lang = arena.dupe(u8, std.mem.span(self.language.as(gtk.Editable).getText())) catch return null;
        const gl = arena.dupe(u8, std.mem.span(self.gloss.as(gtk.Editable).getText())) catch return null;
        const src = arena.dupe(u8, std.mem.span(self.source.as(gtk.Editable).getText())) catch return null;
        const nt = self.getText(self.notes, arena) catch return null;
        const pt = self.getText(self.prons, arena) catch return null;
        var list: std.ArrayList(dict.Pronunciation) = .empty;
        var lines = std.mem.splitScalar(u8, pt, '\n');
        var n: usize = 0;
        while (lines.next()) |raw| {
            n += 1;
            const line = std.mem.trim(u8, raw, " \t\r");
            if (line.len == 0) continue;
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse {
                self.badLine(n);
                return null;
            };
            const sys = std.meta.stringToEnum(dict.System, std.mem.trim(u8, line[0..colon], " \t")) orelse {
                self.badLine(n);
                return null;
            };
            list.append(arena, .{ .system = sys, .text = std.mem.trim(u8, line[colon + 1 ..], " \t") }) catch return null;
        }
        return .{ .headword = std.mem.trim(u8, hw, " \t"), .language = std.mem.trim(u8, lang, " \t"), .pronunciations = list.items, .gloss = gl, .notes = nt, .source = src };
    }

    fn badLine(self: *DictionaryView, n: usize) void {
        var buf: [400]u8 = undefined;
        self.setStatus(i18n.fmt(&buf, tr("Pronunciation line {n} must look like \"ipa: …\", \"reio: …\" or \"other: …\". Nothing was saved."), .{ .n = n }));
    }

    fn onSaveEntry(_: *gtk.Button, self: *DictionaryView) callconv(.c) void {
        var arena_state = std.heap.ArenaAllocator.init(self.gpa);
        defer arena_state.deinit();
        const in = self.readForm(arena_state.allocator()) orelse return;
        if (self.selected) |idx| {
            self.d.update(idx, in) catch |e| return self.setStatus(editError(e));
        } else {
            const idx = self.d.add(in) catch |e| return self.setStatus(editError(e));
            self.selected = idx;
        }
        const stored = self.persist();
        self.search.as(gtk.Editable).setText("");
        self.refresh();
        if (stored) self.setStatus(tr("Saved.")) else if (self.protect) self.setStatus(tr("Kept in this window only: the stored file is protected (see above); use Export."));
    }

    fn editError(e: anyerror) []const u8 {
        return switch (e) {
            error.EmptyHeadword => tr("Not saved: the headword is empty."),
            error.EmptyLanguage => tr("Not saved: the language is empty."),
            error.FieldTooLong => tr("Not saved: a field is too long."),
            error.TooManyPronunciations => tr("Not saved: too many pronunciations (at most 32)."),
            error.EmptyPronunciation => tr("Not saved: a pronunciation line has no text after the colon."),
            error.ControlCharacter => tr("Not saved: a field contains a NUL character."),
            error.InvalidUtf8 => tr("Not saved: a field is not valid UTF-8."),
            error.Duplicate => tr("Not saved: an entry with this headword and language already exists. Nothing was overwritten."),
            error.ReadOnly => tr("Imported entries are read-only. Use Copy to new."),
            error.TooManyEntries => tr("Not saved: the dictionary is full."),
            else => tr("Not saved."),
        };
    }

    fn onDelete(_: *gtk.Button, self: *DictionaryView) callconv(.c) void {
        const idx = self.selected orelse return self.setStatus(tr("Select one of your entries first."));
        self.d.remove(idx) catch |e| return self.setStatus(editError(e));
        self.selected = null;
        _ = self.persist();
        self.refresh();
        self.setStatus(tr("Entry deleted. Export keeps a backup of everything else."));
    }

    // ---- import and export ----

    fn onImport(_: *gtk.Button, self: *DictionaryView) callconv(.c) void {
        self.showFileDialog(.import);
    }
    fn onExport(_: *gtk.Button, self: *DictionaryView) callconv(.c) void {
        self.showFileDialog(.export_json);
    }

    fn showFileDialog(self: *DictionaryView, kind: Pending) void {
        const dlg = gtk.FileDialog.new();
        self.pending = kind;
        if (kind == .import) {
            dlg.setTitle(tr("Import dictionary").ptr);
            dlg.open(self.window, null, &onFileChosen, self);
        } else {
            dlg.setTitle(tr("Export dictionary").ptr);
            dlg.setInitialName("dictionary.json");
            dlg.save(self.window, null, &onFileChosen, self);
        }
    }

    fn onFileChosen(src: ?*gobject.Object, res: *gio.AsyncResult, data: ?*anyopaque) callconv(.c) void {
        const self: *DictionaryView = @ptrCast(@alignCast(data.?));
        const kind = self.pending;
        self.pending = .none;
        const dlg: *gtk.FileDialog = @ptrCast(@alignCast(src.?));
        var err: ?*glib.Error = null;
        const file = (if (kind == .import) dlg.openFinish(res, &err) else dlg.saveFinish(res, &err)) orelse {
            if (err) |e| e.free();
            return;
        };
        defer file.as(gobject.Object).unref();
        const cpath = file.getPath() orelse return self.setStatus(tr("That location has no local path."));
        defer glib.free(cpath);
        const path = std.mem.span(cpath);
        switch (kind) {
            .import => self.importFrom(path),
            .export_json => self.exportTo(path),
            .none => {},
        }
    }

    fn exportTo(self: *DictionaryView, path: []const u8) void {
        const json = dict.toJson(self.gpa, &self.d) catch return self.setStatus(tr("Out of memory while exporting."));
        defer self.gpa.free(json);
        files.writeAtomic(self.io, path, json) catch |e| {
            var buf: [1200]u8 = undefined;
            return self.setStatus(i18n.fmt(&buf, tr("Not exported: {err} ({path})."), .{ .err = @errorName(e), .path = path }));
        };
        var buf: [600]u8 = undefined;
        self.setStatus(i18n.fmt(&buf, tr("Exported {n} entries."), .{ .n = self.d.entries.items.len }));
    }

    fn importFrom(self: *DictionaryView, path: []const u8) void {
        var buf: [1400]u8 = undefined;
        const bytes = files.readAll(self.gpa, self.io, path) catch |e|
            return self.setStatus(i18n.fmt(&buf, tr("Cannot read {path}: {err}"), .{ .path = path, .err = @errorName(e) }));
        defer self.gpa.free(bytes);
        var diag: dict.Diagnostic = .{};
        const inc = dict.fromJson(self.gpa, bytes, &diag) catch |e|
            return self.setStatus(i18n.fmt(&buf, tr("{path} is not a usable dictionary ({err}, entry {entry}). Nothing was imported."), .{ .path = path, .err = @errorName(e), .entry = diag.entry }));
        const plan = dict.planImport(self.gpa, &self.d, &inc) catch {
            var tmp = inc;
            tmp.deinit();
            return self.setStatus(tr("Out of memory while preparing the import."));
        };
        if (self.incoming) |*old| old.deinit();
        self.gpa.free(self.plan);
        self.incoming = inc;
        self.plan = plan;

        var counts = std.mem.zeroes([4]usize);
        for (plan) |p| counts[@backingInt(p.action)] += 1;
        const n_new = counts[@backingInt(dict.Action.new)];
        const n_same = counts[@backingInt(dict.Action.identical)];
        const n_conf = counts[@backingInt(dict.Action.conflict)];
        const n_rep = counts[@backingInt(dict.Action.repeated_in_file)];
        var dbuf: [1800]u8 = undefined;
        const detail = i18n.fmt(&dbuf, tr("Entries in the file: {total}\n  New: {new}\n  Already here and identical: {same}\n  Same headword and language as one of yours, but different: {conflict}\n  Repeats of an earlier entry in the same file (skipped): {repeats}\n\nImported entries are marked [imported] and are read-only. Existing entries are changed only if you choose Replace."), .{ .total = plan.len, .new = n_new, .same = n_same, .conflict = n_conf, .repeats = n_rep });
        const ask = gtk.AlertDialog.new(tr("Import dictionary").ptr);
        ask.setDetail(detail.ptr);
        ask.setButtons(@ptrCast(&[_]?[*:0]const u8{ tr("Cancel").ptr, tr("Add new only").ptr, tr("Keep both on conflict").ptr, tr("Replace conflicting").ptr, null }));
        ask.setCancelButton(0);
        ask.setDefaultButton(1);
        ask.choose(self.window, null, &onImportAnswer, self);
    }

    fn onImportAnswer(src: ?*gobject.Object, res: *gio.AsyncResult, data: ?*anyopaque) callconv(.c) void {
        const self: *DictionaryView = @ptrCast(@alignCast(data.?));
        const dlg: *gtk.AlertDialog = @ptrCast(@alignCast(src.?));
        var err: ?*glib.Error = null;
        const choice = dlg.chooseFinish(res, &err);
        if (err) |e| {
            e.free();
            return self.discardIncoming(tr("Import cancelled. Nothing was changed."));
        }
        const policy: dict.Policy = switch (choice) {
            1 => .skip_existing,
            2 => .keep_both,
            3 => .replace,
            else => return self.discardIncoming(tr("Import cancelled. Nothing was changed.")),
        };
        const inc = &(self.incoming orelse return);
        const r = dict.applyImport(&self.d, inc, self.plan, policy) catch |e| {
            self.discardIncoming("");
            _ = self.persist();
            self.refresh();
            var buf: [400]u8 = undefined;
            return self.setStatus(i18n.fmt(&buf, tr("Import stopped early: {err}. Entries already added were kept."), .{ .err = @errorName(e) }));
        };
        self.discardIncoming("");
        self.selected = null;
        const stored = self.persist();
        self.refresh();
        var buf: [800]u8 = undefined;
        self.setStatus(i18n.fmt(&buf, tr("Imported: {added} added, {replaced} replaced, {skipped} skipped.{note}"), .{ .added = r.added, .replaced = r.replaced, .skipped = r.skipped, .note = if (stored) "" else tr(" Not stored on disk (see above); use Export.") }));
    }

    fn discardIncoming(self: *DictionaryView, msg: []const u8) void {
        if (self.incoming) |*i| i.deinit();
        self.incoming = null;
        self.gpa.free(self.plan);
        self.plan = &.{};
        if (msg.len > 0) self.setStatus(msg);
    }
};

fn fmtZ(buf: []u8, comptime f: []const u8, args: anytype) ?[:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch null;
}

fn fmtOr(buf: []u8, fallback: [:0]const u8, comptime f: []const u8, args: anytype) [:0]const u8 {
    return fmtZ(buf, f, args) orelse fallback;
}
