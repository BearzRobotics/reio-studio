// SPDX-License-Identifier: GPL-2.0-or-later
//! The transcription workspace view (SPECS 7.3). One `TranscriptView` owns a `Transcript`
//! (core) and the GTK rows that edit it. Rows are rebuilt from the model after structural
//! changes (open, new, undo, redo, add, delete); typing in a cell updates the model in place.
//! All GTK calls run on the main thread. File I/O is synchronous and small (bounded sizes).

const std = @import("std");
const gio = @import("gio2");
const gobject = @import("gobject2");
const gdk = @import("gdk4");
const gtk = @import("gtk4");
const reio = @import("reio_core");
const files = @import("files");
const pdf_export = @import("pdf_export");
const Browser = @import("browser.zig").Browser;
const ts = reio.transcript;
const i18n = @import("i18n");
const tr = i18n.tr;

const font_family = "RE_iO Script";
/// Display name of a transcript column (the track names in the saved files are not these).
fn colName(i: usize) [:0]const u8 {
    return switch (i) {
        0 => tr("Text"),
        1 => tr("IPA"),
        2 => tr("RE_iO"),
        else => tr("Note"),
    };
}

const Cell = struct { view: *TranscriptView, seg: usize, col: ts.Column };

const Pending = enum { none, save_as, open, export_text, export_csv, export_pdf };
const Discard = enum { new, open, close };

pub const TranscriptView = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    browser: *Browser,
    window: *gtk.Window,
    /// Optional TrueType font path from config (`pdf.font`), borrowed; null if unset.
    pdf_font_path: ?[]const u8 = null,

    t: ts.Transcript,
    path: ?[]u8 = null,

    rows: *gtk.Box = undefined,
    status: *gtk.Label = undefined,
    codes: *gtk.Entry = undefined,
    find_entry: *gtk.Entry = undefined,
    undo_btn: *gtk.Button = undefined,
    redo_btn: *gtk.Button = undefined,

    entries: std.ArrayList([ts.column_count]*gtk.Entry) = .empty,
    cells: std.ArrayList(*Cell) = .empty,
    /// Segment the toolbar actions apply to: the one whose entry was focused last.
    current: usize = 0,
    updating: bool = false,
    last_hit: ?ts.Transcript.Hit = null,
    pending: Pending = .none,
    force_close: bool = false,

    pub fn build(self: *TranscriptView) *gtk.Box {
        self.t = ts.Transcript.init(self.gpa);
        installCss();

        const root = gtk.Box.new(.vertical, 6);
        const w = root.as(gtk.Widget);
        w.setMarginTop(6);
        w.setMarginBottom(6);
        w.setMarginStart(6);
        w.setMarginEnd(6);

        const bar = gtk.Box.new(.horizontal, 6);
        _ = self.button(bar, tr("New"), tr("Start an empty transcript"), &onNew);
        _ = self.button(bar, tr("Open…"), tr("Open a transcript project (.json)"), &onOpen);
        _ = self.button(bar, tr("Save"), tr("Save the project"), &onSave);
        _ = self.button(bar, tr("Save As…"), tr("Save under a new name"), &onSaveAs);
        _ = self.button(bar, tr("Export text…"), tr("Export plain text"), &onExportText);
        _ = self.button(bar, tr("Export CSV…"), tr("Export CSV (text, ipa, reio, note)"), &onExportCsv);
        _ = self.button(bar, tr("Export PDF…"), tr("Export a PDF with the RE_iO font embedded"), &onExportPdf);
        self.undo_btn = self.button(bar, tr("Undo"), tr("Undo the last change"), &onUndo);
        self.redo_btn = self.button(bar, tr("Redo"), tr("Redo"), &onRedo);
        root.append(bar.as(gtk.Widget));

        const bar2 = gtk.Box.new(.horizontal, 6);
        _ = self.button(bar2, tr("Add segment"), tr("Insert an empty segment after the current one"), &onAdd);
        _ = self.button(bar2, tr("Delete segment"), tr("Delete the current segment (undoable)"), &onDelete);
        _ = self.button(bar2, tr("Insert selected sound"), tr("Insert the sound selected in the Explorer into the current RE_iO cell"), &onInsertSelected);
        self.codes = gtk.Entry.new();
        self.codes.setPlaceholderText(tr("typing codes, e.g. a111 b111").ptr);
        self.codes.as(gtk.Widget).setHexpand(1);
        bar2.append(self.codes.as(gtk.Widget));
        _ = self.button(bar2, tr("Insert codes"), tr("Convert typing codes through the loaded dataset and insert them into the current RE_iO cell"), &onInsertCodes);
        root.append(bar2.as(gtk.Widget));

        const bar3 = gtk.Box.new(.horizontal, 6);
        self.find_entry = gtk.Entry.new();
        self.find_entry.setPlaceholderText(tr("find in all tracks").ptr);
        self.find_entry.as(gtk.Widget).setHexpand(1);
        bar3.append(self.find_entry.as(gtk.Widget));
        _ = self.button(bar3, tr("Find next"), tr("Select the next cell containing the text"), &onFind);
        root.append(bar3.as(gtk.Widget));

        self.rows = gtk.Box.new(.vertical, 4);
        const scroll = gtk.ScrolledWindow.new();
        scroll.setChild(self.rows.as(gtk.Widget));
        scroll.as(gtk.Widget).setVexpand(1);
        root.append(scroll.as(gtk.Widget));

        self.status = gtk.Label.new(tr("Tracks are your own input; nothing is converted between them automatically.").ptr);
        self.status.setXalign(0);
        self.status.setWrap(1);
        root.append(self.status.as(gtk.Widget));

        _ = gtk.Window.signals.close_request.connect(self.window, *TranscriptView, &onCloseRequest, self, .{});
        self.rebuild();
        return root;
    }

    fn button(self: *TranscriptView, box: *gtk.Box, label: [:0]const u8, tip: [:0]const u8, cb: *const fn (*gtk.Button, *TranscriptView) callconv(.c) void) *gtk.Button {
        const b = gtk.Button.newWithLabel(label.ptr);
        b.as(gtk.Widget).setTooltipText(tip.ptr);
        _ = gtk.Button.signals.clicked.connect(b, *TranscriptView, cb, self, .{});
        box.append(b.as(gtk.Widget));
        return b;
    }

    pub fn deinit(self: *TranscriptView) void {
        self.freeCells();
        self.entries.deinit(self.gpa);
        self.cells.deinit(self.gpa);
        if (self.path) |p| self.gpa.free(p);
        self.t.deinit();
    }

    // ---- model <-> widgets ----

    fn freeCells(self: *TranscriptView) void {
        for (self.cells.items) |c| self.gpa.destroy(c);
        self.cells.clearRetainingCapacity();
        self.entries.clearRetainingCapacity();
    }

    fn rebuild(self: *TranscriptView) void {
        self.updating = true;
        defer self.updating = false;
        while (self.rows.as(gtk.Widget).getFirstChild()) |c| self.rows.remove(c);
        self.freeCells();
        for (self.t.segments.items, 0..) |seg, i| {
            const row = gtk.Box.new(.horizontal, 4);
            var nb: [16]u8 = undefined;
            const n = gtk.Label.new(fmtOr(&nb, "?", "{d}", .{i + 1}).ptr);
            n.as(gtk.Widget).setSizeRequest(32, -1);
            row.append(n.as(gtk.Widget));
            var group: [ts.column_count]*gtk.Entry = undefined;
            for (0..ts.column_count) |ci| {
                const e = gtk.Entry.new();
                e.setPlaceholderText(colName(ci).ptr);
                e.as(gtk.Widget).setHexpand(1);
                if (ci == @backingInt(ts.Column.reio)) e.as(gtk.Widget).addCssClass("reio-glyph");
                const z = self.gpa.dupeSentinel(u8, seg.cols[ci], 0) catch {
                    self.setStatus(tr("Out of memory while building the view."));
                    return;
                };
                defer self.gpa.free(z);
                e.as(gtk.Editable).setText(z.ptr);
                const cell = self.gpa.create(Cell) catch return;
                cell.* = .{ .view = self, .seg = i, .col = @fromBackingInt(@intCast(ci)) };
                self.cells.append(self.gpa, cell) catch return;
                _ = gtk.Editable.signals.changed.connect(e, *Cell, &onChanged, cell, .{});
                const fc = gtk.EventControllerFocus.new();
                _ = gtk.EventControllerFocus.signals.enter.connect(fc, *Cell, &onFocus, cell, .{});
                e.as(gtk.Widget).addController(fc.as(gtk.EventController));
                row.append(e.as(gtk.Widget));
                group[ci] = e;
            }
            self.entries.append(self.gpa, group) catch return;
            self.rows.append(row.as(gtk.Widget));
        }
        if (self.current >= self.t.segments.items.len) self.current = if (self.t.segments.items.len > 0) self.t.segments.items.len - 1 else 0;
        self.refresh();
    }

    /// Button sensitivity and window title.
    fn refresh(self: *TranscriptView) void {
        self.undo_btn.as(gtk.Widget).setSensitive(@intFromBool(self.t.canUndo()));
        self.redo_btn.as(gtk.Widget).setSensitive(@intFromBool(self.t.canRedo()));
        var buf: [1024]u8 = undefined;
        const name = if (self.path) |p| std.fs.path.basename(p) else tr("untitled");
        const title = i18n.fmt(&buf, tr("RE_iO Studio: {name}{dirty}"), .{ .name = name, .dirty = if (self.t.dirty) " *" else "" });
        self.window.setTitle(title.ptr);
    }

    fn setStatus(self: *TranscriptView, text: []const u8) void {
        var buf: [2048]u8 = undefined;
        self.status.setText(fmtOr(&buf, tr("(message too long)"), "{s}", .{text}).ptr);
    }

    fn onChanged(e: *gtk.Entry, cell: *Cell) callconv(.c) void {
        const self = cell.view;
        if (self.updating) return;
        const text = std.mem.span(e.as(gtk.Editable).getText());
        self.t.setCell(cell.seg, cell.col, text) catch |err| {
            self.setStatus(switch (err) {
                error.CellTooLong => tr("That cell is too long (limit 64 KiB); the change was not kept."),
                else => tr("The change could not be recorded."),
            });
            return;
        };
        self.refresh();
    }

    fn onFocus(_: *gtk.EventControllerFocus, cell: *Cell) callconv(.c) void {
        cell.view.current = cell.seg;
    }

    // ---- toolbar actions ----

    fn onUndo(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        self.t.undo() catch return self.setStatus(tr("Undo failed (out of memory)."));
        self.rebuild();
    }
    fn onRedo(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        self.t.redo() catch return self.setStatus(tr("Redo failed (out of memory)."));
        self.rebuild();
    }

    fn onAdd(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        const at = if (self.t.segments.items.len == 0) 0 else self.current + 1;
        self.t.insertSegment(at) catch |e| return self.setStatus(if (e == error.TooManySegments) tr("Too many segments.") else tr("Could not add a segment."));
        self.current = at;
        self.rebuild();
        self.focusCell(at, .text);
    }

    fn onDelete(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        if (self.t.segments.items.len == 0) return;
        self.t.deleteSegment(self.current) catch return self.setStatus(tr("Could not delete the segment."));
        self.rebuild();
        self.setStatus(tr("Segment deleted. Undo restores it."));
    }

    fn focusCell(self: *TranscriptView, seg: usize, col: ts.Column) void {
        if (seg >= self.entries.items.len) return;
        _ = self.entries.items[seg][@backingInt(col)].as(gtk.Widget).grabFocus();
    }

    /// Inserts `text` at the cursor of the current segment's RE_iO cell (creating a segment if
    /// there is none). The entry's `changed` signal records the edit.
    fn insertIntoReio(self: *TranscriptView, text: [:0]const u8) void {
        if (self.t.segments.items.len == 0) {
            self.t.insertSegment(0) catch return self.setStatus(tr("Could not add a segment."));
            self.current = 0;
            self.rebuild();
        }
        const e = self.entries.items[self.current][@backingInt(ts.Column.reio)];
        const ed = e.as(gtk.Editable);
        var pos: c_int = ed.getPosition();
        ed.insertText(text.ptr, -1, &pos);
        ed.setPosition(pos);
        _ = e.as(gtk.Widget).grabFocus();
    }

    fn onInsertSelected(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        const sel = self.browser.selected orelse return self.setStatus(tr("Select a sound in the Explorer first."));
        const cp = self.browser.ds.sounds[sel].codepoint;
        var u: [5]u8 = std.mem.zeroes([5]u8);
        _ = std.unicode.utf8Encode(cp, u[0..4]) catch return;
        self.insertIntoReio(@ptrCast(u[0..std.mem.indexOfScalar(u8, &u, 0).? :0]));
        self.setStatus(tr("Inserted the selected sound."));
    }

    fn onInsertCodes(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        const input = std.mem.span(self.codes.as(gtk.Editable).getText());
        if (input.len == 0) return;
        const conv = reio.transcript.convertTypingCodes(self.gpa, self.browser.ds, input) catch return self.setStatus(tr("Out of memory."));
        defer conv.deinit(self.gpa);
        const z = self.gpa.dupeSentinel(u8, conv.text, 0) catch return self.setStatus(tr("Out of memory."));
        defer self.gpa.free(z);
        self.insertIntoReio(z);
        if (conv.unresolved.len == 0) {
            self.setStatus(tr("Inserted."));
        } else {
            var buf: [1536]u8 = undefined;
            var w: std.Io.Writer = .fixed(&buf);
            w.writeAll(tr("Kept as typed (not a typing code in this dataset):")) catch {};
            for (conv.unresolved[0..@min(conv.unresolved.len, 8)]) |u| w.print(" {s}", .{u}) catch {};
            if (conv.unresolved.len > 8) {
                var nb: [256]u8 = undefined;
                w.print(" {s}", .{i18n.fmt(&nb, tr("and {n} more"), .{ .n = conv.unresolved.len - 8 })}) catch {};
            }
            self.setStatus(w.buffered());
        }
    }

    fn onFind(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        const needle = std.mem.span(self.find_entry.as(gtk.Editable).getText());
        var seg: usize = 0;
        var col: ts.Column = .text;
        if (self.last_hit) |h| {
            seg = h.seg;
            if (@backingInt(h.col) + 1 < ts.column_count) {
                col = @fromBackingInt(@intCast(@backingInt(h.col) + 1));
            } else {
                seg += 1;
            }
        }
        var hit = self.t.find(needle, seg, col);
        if (hit == null and self.last_hit != null) hit = self.t.find(needle, 0, .text); // wrap around
        self.last_hit = hit;
        if (hit) |h| {
            self.current = h.seg;
            self.focusCell(h.seg, h.col);
            var buf: [256]u8 = undefined;
            self.setStatus(i18n.fmt(&buf, tr("Found in segment {seg}, {track}."), .{ .seg = h.seg + 1, .track = colName(@backingInt(h.col)) }));
        } else self.setStatus(tr("Not found."));
    }

    // ---- files ----

    fn onNew(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        self.confirmDiscard(.new);
    }
    fn onOpen(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        self.confirmDiscard(.open);
    }

    fn proceed(self: *TranscriptView, what: Discard) void {
        switch (what) {
            .new => {
                self.t.deinit();
                self.t = ts.Transcript.init(self.gpa);
                if (self.path) |p| self.gpa.free(p);
                self.path = null;
                self.last_hit = null;
                self.current = 0;
                self.rebuild();
                self.setStatus(tr("New transcript."));
            },
            .open => self.showFileDialog(.open),
            .close => {
                self.force_close = true;
                self.window.close();
            },
        }
    }

    /// Runs `what` now if nothing is unsaved; otherwise asks first.
    fn confirmDiscard(self: *TranscriptView, what: Discard) void {
        if (!self.t.dirty) return self.proceed(what);
        const ask = gtk.AlertDialog.new(tr("Discard unsaved changes?").ptr);
        ask.setDetail(tr("The transcript has changes that were not saved. Choose Cancel, then Save, to keep them.").ptr);
        ask.setButtons(@ptrCast(&[_]?[*:0]const u8{ tr("Cancel").ptr, tr("Discard changes").ptr, null }));
        ask.setCancelButton(0);
        ask.setDefaultButton(0);
        const ctx = self.gpa.create(DiscardCtx) catch return;
        ctx.* = .{ .view = self, .what = what };
        ask.choose(self.window, null, &onDiscardAnswer, ctx);
    }

    const DiscardCtx = struct { view: *TranscriptView, what: Discard };

    fn onDiscardAnswer(src: ?*gobject.Object, res: *gio.AsyncResult, data: ?*anyopaque) callconv(.c) void {
        const ctx: *DiscardCtx = @ptrCast(@alignCast(data.?));
        const view = ctx.view;
        const what = ctx.what;
        view.gpa.destroy(ctx);
        const dlg: *gtk.AlertDialog = @ptrCast(@alignCast(src.?));
        var err: ?*@import("glib2").Error = null;
        const choice = dlg.chooseFinish(res, &err);
        if (err) |e| {
            e.free();
            return; // dismissed: keep the work
        }
        if (choice == 1) {
            view.t.dirty = false; // explicit discard
            view.proceed(what);
        }
    }

    fn onCloseRequest(_: *gtk.Window, self: *TranscriptView) callconv(.c) c_int {
        if (self.force_close or !self.t.dirty) return 0;
        self.confirmDiscard(.close);
        return 1;
    }

    fn showFileDialog(self: *TranscriptView, kind: Pending) void {
        const dlg = gtk.FileDialog.new();
        self.pending = kind;
        switch (kind) {
            .open => {
                dlg.setTitle(tr("Open transcript").ptr);
                dlg.open(self.window, null, &onFileChosen, self);
            },
            .save_as => {
                dlg.setTitle(tr("Save transcript").ptr);
                dlg.setInitialName("transcript.json");
                dlg.save(self.window, null, &onFileChosen, self);
            },
            .export_text => {
                dlg.setTitle(tr("Export plain text").ptr);
                dlg.setInitialName("transcript.txt");
                dlg.save(self.window, null, &onFileChosen, self);
            },
            .export_pdf => {
                dlg.setTitle(tr("Export PDF").ptr);
                dlg.setInitialName("transcript.pdf");
                dlg.save(self.window, null, &onFileChosen, self);
            },
            .export_csv => {
                dlg.setTitle(tr("Export CSV").ptr);
                dlg.setInitialName("transcript.csv");
                dlg.save(self.window, null, &onFileChosen, self);
            },
            .none => {},
        }
    }

    fn onFileChosen(src: ?*gobject.Object, res: *gio.AsyncResult, data: ?*anyopaque) callconv(.c) void {
        const self: *TranscriptView = @ptrCast(@alignCast(data.?));
        const kind = self.pending;
        self.pending = .none;
        const dlg: *gtk.FileDialog = @ptrCast(@alignCast(src.?));
        var err: ?*@import("glib2").Error = null;
        const file = (if (kind == .open) dlg.openFinish(res, &err) else dlg.saveFinish(res, &err)) orelse {
            if (err) |e| e.free(); // cancelled or failed to open the dialog: nothing to do
            return;
        };
        defer file.as(gobject.Object).unref();
        const cpath = file.getPath() orelse return self.setStatus(tr("That location has no local path."));
        defer @import("glib2").free(cpath);
        const path = std.mem.span(cpath);
        switch (kind) {
            .open => self.openPath(path),
            .save_as => self.saveTo(path),
            .export_text => self.exportTo(path, false),
            .export_csv => self.exportTo(path, true),
            .export_pdf => self.exportPdf(path),
            .none => {},
        }
    }

    fn datasetRef(self: *TranscriptView, hex: *[64]u8) ts.DatasetRef {
        hex.* = ts.hexChecksum(self.browser.ds.checksum);
        return .{ .source = self.browser.source, .sha256 = hex };
    }

    fn onSave(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        if (self.path) |p| self.saveTo(p) else self.showFileDialog(.save_as);
    }
    fn onSaveAs(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        self.showFileDialog(.save_as);
    }
    fn onExportText(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        self.showFileDialog(.export_text);
    }
    fn onExportCsv(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        self.showFileDialog(.export_csv);
    }

    fn onExportPdf(_: *gtk.Button, self: *TranscriptView) callconv(.c) void {
        self.showFileDialog(.export_pdf);
    }

    fn exportPdf(self: *TranscriptView, path: []const u8) void {
        const body: ?[]u8 = if (self.pdf_font_path) |fp| files.readAll(self.gpa, self.io, fp) catch |e| {
            var buf: [1200]u8 = undefined;
            return self.setStatus(i18n.fmt(&buf, tr("Not exported: cannot read the PDF font {path}: {err}."), .{ .path = fp, .err = @errorName(e) }));
        } else null;
        defer if (body) |b| self.gpa.free(b);
        var rep: pdf_export.Report = .{};
        const bytes = pdf_export.render(self.gpa, &self.t, .{
            .reio_font = @embedFile("bundled-font"),
            .body_font = body,
            .title = self.t.title,
        }, &rep) catch |e| {
            var buf: [1600]u8 = undefined;
            return self.setStatus(switch (e) {
                error.UncoveredText => blk: {
                    var cp: [16]u8 = undefined;
                    const cps = std.fmt.bufPrint(&cp, "U+{X:0>4}", .{rep.character}) catch "";
                    break :blk i18n.fmt(&buf, tr("Not exported: segment {seg}, {track} contains {cp}, which no available PDF font can draw. Set pdf.font in the configuration file (see reio-studio-config(5)) to a TrueType font that covers it. Nothing was changed or dropped."), .{ .seg = rep.segment + 1, .track = colName(@backingInt(rep.column)), .cp = cps });
                },
                error.FontRefused => tr("Not exported: a font was refused (not a usable TrueType font, or it forbids embedding)."),
                else => i18n.fmt(&buf, tr("Not exported: {err}."), .{ .err = @errorName(e) }),
            });
        };
        defer self.gpa.free(bytes);
        files.writeAtomic(self.io, path, bytes) catch |e| {
            var buf: [1200]u8 = undefined;
            return self.setStatus(i18n.fmt(&buf, tr("Not exported: {err} ({path})."), .{ .err = @errorName(e), .path = path }));
        };
        self.setStatus(tr("Exported PDF (RE_iO Script font embedded; only the glyphs used are stored)."));
    }

    fn saveTo(self: *TranscriptView, path: []const u8) void {
        var hex: [64]u8 = undefined;
        const json = ts.toJson(self.gpa, &self.t, self.datasetRef(&hex)) catch return self.setStatus(tr("Out of memory while saving."));
        defer self.gpa.free(json);
        files.writeAtomic(self.io, path, json) catch |e| {
            var buf: [1200]u8 = undefined;
            return self.setStatus(i18n.fmt(&buf, tr("Not saved: {err} ({path}). Your work is still open and any existing file is unchanged."), .{ .err = @errorName(e), .path = path }));
        };
        const owned = self.gpa.dupe(u8, path) catch null;
        if (owned) |o| {
            if (self.path) |old| self.gpa.free(old);
            self.path = o;
        }
        self.t.markSaved();
        self.refresh();
        self.setStatus(tr("Saved."));
    }

    fn exportTo(self: *TranscriptView, path: []const u8, csv: bool) void {
        const data = (if (csv) ts.toCsv(self.gpa, &self.t) else ts.toPlainText(self.gpa, &self.t)) catch return self.setStatus(tr("Out of memory while exporting."));
        defer self.gpa.free(data);
        files.writeAtomic(self.io, path, data) catch |e| {
            var buf: [1200]u8 = undefined;
            return self.setStatus(i18n.fmt(&buf, tr("Not exported: {err} ({path})."), .{ .err = @errorName(e), .path = path }));
        };
        self.setStatus(if (csv) tr("Exported CSV. Glyphs are private-use characters: they display only with the RE_iO Script font.") else tr("Exported text. Glyphs are private-use characters: they display only with the RE_iO Script font."));
    }

    fn openPath(self: *TranscriptView, path: []const u8) void {
        const bytes = files.readAll(self.gpa, self.io, path) catch |e| {
            var buf: [1200]u8 = undefined;
            return self.setStatus(i18n.fmt(&buf, tr("Cannot read {path}: {err}"), .{ .path = path, .err = @errorName(e) }));
        };
        defer self.gpa.free(bytes);
        var loaded = ts.fromJson(self.gpa, bytes) catch |e| {
            var buf: [1200]u8 = undefined;
            return self.setStatus(i18n.fmt(&buf, tr("{path} is not a usable transcript project ({err}). Nothing was changed."), .{ .path = path, .err = @errorName(e) }));
        };
        const mismatch = loaded.datasetMismatch(self.browser.ds);
        const src = self.gpa.dupe(u8, loaded.dataset_source) catch "";
        defer if (src.len > 0) self.gpa.free(src);
        // Take the transcript; free the rest of `loaded`.
        const new_t = loaded.transcript;
        self.gpa.free(loaded.dataset_source);
        self.gpa.free(loaded.dataset_sha256);
        self.t.deinit();
        self.t = new_t;
        if (self.path) |p| self.gpa.free(p);
        self.path = self.gpa.dupe(u8, path) catch null;
        self.last_hit = null;
        self.current = 0;
        self.rebuild();
        if (mismatch) {
            var buf: [1536]u8 = undefined;
            self.setStatus(i18n.fmt(&buf, tr("Opened. Warning: this project was made against a different dataset revision ({source}, checksum differs or is unknown); glyph meanings may differ."), .{ .source = src }));
        } else self.setStatus(tr("Opened."));
    }
};

var css_installed = false;

/// App-scoped class for the RE_iO track: only the font family, no colours.
fn installCss() void {
    if (css_installed) return;
    css_installed = true;
    const display = gdk.Display.getDefault() orelse return;
    const provider = gtk.CssProvider.new();
    provider.loadFromString("entry.reio-glyph { font-family: \"" ++ font_family ++ "\"; font-size: 150%; }\n" ++
        "textview.reio-glyph-area { font-family: \"" ++ font_family ++ "\", sans-serif; font-size: 125%; }");
    gtk.StyleContext.addProviderForDisplay(display, provider.as(gtk.StyleProvider), gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
}

fn fmtZ(buf: []u8, comptime f: []const u8, args: anytype) ?[:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch null;
}

fn fmtOr(buf: []u8, fallback: [:0]const u8, comptime f: []const u8, args: anytype) [:0]const u8 {
    return fmtZ(buf, f, args) orelse fallback;
}
