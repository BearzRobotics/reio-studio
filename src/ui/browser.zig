// SPDX-License-Identifier: GPL-2.0-or-later
//! The sound explorer view (SPECS 7.1): search, filters, list, detail pane, pin-to-compare,
//! copy. All state lives in one `Browser` that outlives the window; every GTK call happens on
//! the main thread. The dataset is borrowed and must outlive the Browser.

const std = @import("std");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const pango = @import("pango1");
const reio = @import("reio_core");
const query = reio.query;
const i18n = @import("i18n");
const tr = i18n.tr;

/// The upstream font family name (docs/data/upstream-reio-script.md). Its absence is reported,
/// never papered over.
const font_family = "RE_iO Script";

pub const Browser = struct {
    gpa: std.mem.Allocator,
    ds: *const reio.dataset.Dataset,
    source: []const u8,

    filter: query.Filter = .{},
    text_buf: [256]u8 = undefined,
    place_values: [][]const u8 = &.{},
    manner_values: [][]const u8 = &.{},
    voicing_values: [][]const u8 = &.{},

    selected: ?u32 = null,
    pinned: ?u32 = null,
    font_present: bool = false,

    list: *gtk.ListBox = undefined,
    count: *gtk.Label = undefined,
    glyph: *gtk.Label = undefined,
    detail: *gtk.Label = undefined,
    pin_status: *gtk.Label = undefined,
    related: *gtk.Label = undefined,

    /// Builds the whole view into a box. `arena` owns strings handed to GTK as C strings.
    pub fn build(self: *Browser, arena: std.mem.Allocator, window: *gtk.Widget) !*gtk.Box {
        self.place_values = try query.distinct(arena, self.ds, .place);
        self.manner_values = try query.distinct(arena, self.ds, .manner);
        self.voicing_values = try query.distinct(arena, self.ds, .voicing);
        self.font_present = fontPresent(window);

        const root = gtk.Box.new(.vertical, 6);
        const w = root.as(gtk.Widget);
        w.setMarginTop(6);
        w.setMarginBottom(6);
        w.setMarginStart(6);
        w.setMarginEnd(6);

        // Summary and honesty notes.
        var buf: [1536]u8 = undefined;
        var attested: usize = 0;
        for (self.ds.sounds) |s| attested += @intFromBool(s.attested);
        const summary = i18n.fmt(&buf, tr("{source}: {total} sounds, {attested} marked attested by upstream (a source assertion, not verified). Voicing labels are upstream's unconfirmed inference. No IPA mappings are available."), .{ .source = self.source, .total = self.ds.sounds.len, .attested = attested });
        root.append(label(summary).as(gtk.Widget));
        if (!self.font_present) {
            var fb: [1024]u8 = undefined;
            root.append(label(i18n.fmt(&fb, tr("The font \"{font}\" is not installed, so glyphs cannot be drawn; the text descriptions below are complete. Install your authorized copy of the font (for example into ~/.local/share/fonts, then run fc-cache -f) and restart."), .{ .font = font_family })).as(gtk.Widget));
        }

        // Search and filters.
        const bar = gtk.Box.new(.horizontal, 6);
        const search = gtk.SearchEntry.new();
        search.as(gtk.Widget).setHexpand(1);
        _ = gtk.SearchEntry.signals.search_changed.connect(search, *Browser, &onSearch, self, .{});
        bar.append(search.as(gtk.Widget));
        try self.addDropDown(arena, bar, tr("Any place"), self.place_values, "place");
        try self.addDropDown(arena, bar, tr("Any manner"), self.manner_values, "manner");
        try self.addDropDown(arena, bar, tr("Any voicing"), self.voicing_values, "voicing");
        const att = gtk.DropDown.newFromStrings(@ptrCast(&[_]?[*:0]const u8{ tr("All sounds").ptr, tr("Attested only").ptr, tr("Not attested").ptr, null }));
        _ = gobject.Object.signals.notify.connect(att, *Browser, &onAttested, self, .{ .detail = "selected" });
        bar.append(att.as(gtk.Widget));
        root.append(bar.as(gtk.Widget));

        // List.
        self.list = gtk.ListBox.new();
        self.list.setSelectionMode(.browse);
        self.list.setFilterFunc(&filterRow, self, null);
        for (self.ds.sounds) |s| {
            var rb: [1024]u8 = undefined;
            var cb: [16]u8 = undefined;
            const tmpl = if (s.attested) tr("{cp}  {code}  {place} / {manner} / {voicing}  [attested]") else tr("{cp}  {code}  {place} / {manner} / {voicing}");
            const text = i18n.fmt(&rb, tmpl, .{ .cp = cpStr(&cb, s.codepoint), .code = s.typing_code, .place = s.place_name, .manner = s.manner, .voicing = s.voicing });
            const l = label(text);
            self.list.append(l.as(gtk.Widget));
        }
        _ = gtk.ListBox.signals.row_selected.connect(self.list, *Browser, &onRowSelected, self, .{});
        const scroll = gtk.ScrolledWindow.new();
        scroll.setChild(self.list.as(gtk.Widget));
        scroll.as(gtk.Widget).setVexpand(1);
        root.append(scroll.as(gtk.Widget));

        self.count = label("");
        root.append(self.count.as(gtk.Widget));

        // Detail pane.
        self.glyph = gtk.Label.new(null);
        self.glyph.setXalign(0);
        root.append(self.glyph.as(gtk.Widget));
        self.detail = label(tr("Select a sound to see its properties."));
        self.detail.setSelectable(1);
        root.append(self.detail.as(gtk.Widget));
        self.pin_status = label("");
        root.append(self.pin_status.as(gtk.Widget));

        self.related = label("");
        root.append(self.related.as(gtk.Widget));

        const buttons = gtk.Box.new(.horizontal, 6);
        addButton(buttons, tr("Copy glyph"), &onCopyGlyph, self);
        addButton(buttons, tr("Copy description"), &onCopyDescription, self);
        addButton(buttons, tr("Pin for comparison"), &onPin, self);
        addButton(buttons, tr("Unpin"), &onUnpin, self);
        root.append(buttons.as(gtk.Widget));

        self.refreshCount();
        return root;
    }

    fn addDropDown(self: *Browser, arena: std.mem.Allocator, bar: *gtk.Box, any: [:0]const u8, values: []const []const u8, comptime which: []const u8) !void {
        // GtkStringList wants a NULL-terminated array of C strings.
        const items = try arena.alloc(?[*:0]const u8, values.len + 2);
        items[0] = any.ptr;
        for (values, 1..) |v, i| items[i] = (try arena.dupeSentinel(u8, v, 0)).ptr;
        items[values.len + 1] = null;
        const dd = gtk.DropDown.newFromStrings(@ptrCast(items.ptr));
        const cb = switch (comptime std.meta.stringToEnum(query.Dimension, which).?) {
            .place => &onPlace,
            .manner => &onManner,
            .voicing => &onVoicing,
        };
        _ = gobject.Object.signals.notify.connect(dd, *Browser, cb, self, .{ .detail = "selected" });
        bar.append(dd.as(gtk.Widget));
    }

    // ---- filtering ----

    fn applyFilter(self: *Browser) void {
        self.list.invalidateFilter();
        self.refreshCount();
    }

    fn refreshCount(self: *Browser) void {
        var n: usize = 0;
        for (self.ds.sounds) |s| n += @intFromBool(query.matches(s, self.filter));
        var buf: [256]u8 = undefined;
        self.count.setText(i18n.fmt(&buf, tr("Showing {shown} of {total} sounds"), .{ .shown = n, .total = self.ds.sounds.len }).ptr);
    }

    fn filterRow(row: *gtk.ListBoxRow, data: ?*anyopaque) callconv(.c) c_int {
        const self: *Browser = @ptrCast(@alignCast(data.?));
        const i = row.getIndex();
        if (i < 0 or i >= self.ds.sounds.len) return 0;
        return @intFromBool(query.matches(self.ds.sounds[@intCast(i)], self.filter));
    }

    fn onSearch(entry: *gtk.SearchEntry, self: *Browser) callconv(.c) void {
        const text = std.mem.span(entry.as(gtk.Editable).getText());
        // Copy: the entry's buffer may change under us. Over-long queries are truncated.
        const n = @min(text.len, self.text_buf.len);
        @memcpy(self.text_buf[0..n], text[0..n]);
        self.filter.text = self.text_buf[0..n];
        self.applyFilter();
    }

    fn onAttested(dd: *gtk.DropDown, _: *gobject.ParamSpec, self: *Browser) callconv(.c) void {
        const sel = dd.getSelected();
        self.filter.attested = switch (sel) {
            1 => .attested,
            2 => .not_attested,
            else => .all,
        };
        self.applyFilter();
    }

    fn pick(values: []const []const u8, dd: *gtk.DropDown) ?[]const u8 {
        const sel = dd.getSelected();
        if (sel == 0 or sel > values.len) return null;
        return values[sel - 1];
    }

    fn onPlace(dd: *gtk.DropDown, _: *gobject.ParamSpec, self: *Browser) callconv(.c) void {
        self.filter.place = pick(self.place_values, dd);
        self.applyFilter();
    }
    fn onManner(dd: *gtk.DropDown, _: *gobject.ParamSpec, self: *Browser) callconv(.c) void {
        self.filter.manner = pick(self.manner_values, dd);
        self.applyFilter();
    }
    fn onVoicing(dd: *gtk.DropDown, _: *gobject.ParamSpec, self: *Browser) callconv(.c) void {
        self.filter.voicing = pick(self.voicing_values, dd);
        self.applyFilter();
    }

    // ---- selection and detail ----

    fn onRowSelected(_: *gtk.ListBox, row: ?*gtk.ListBoxRow, self: *Browser) callconv(.c) void {
        self.selected = if (row) |r| blk: {
            const i = r.getIndex();
            break :blk if (i >= 0 and i < self.ds.sounds.len) @intCast(i) else null;
        } else null;
        self.showDetail();
    }

    fn describe(self: *const Browser, buf: []u8, s: reio.dataset.Sound) []const u8 {
        var cb: [16]u8 = undefined;
        return i18n.fmt(buf, tr("{cp} | typing code {code} | place: {place} | manner: {manner} | voicing: {voicing} (upstream label, unconfirmed) | attested per upstream: {attested} | source file: {source}"), .{
            .cp = cpStr(&cb, s.codepoint),
            .code = s.typing_code,
            .place = s.place_name,
            .manner = s.manner,
            .voicing = s.voicing,
            .attested = if (s.attested) tr("yes") else tr("no"),
            .source = self.source,
        });
    }

    fn showDetail(self: *Browser) void {
        const sel = self.selected orelse {
            self.glyph.setText("");
            self.detail.setText(tr("Select a sound to see its properties.").ptr);
            self.pin_status.setText("");
            self.related.setText("");
            return;
        };
        const s = self.ds.sounds[sel];
        var gb: [64]u8 = undefined;
        if (self.font_present) {
            var u: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(s.codepoint, &u) catch 0;
            self.glyph.setMarkup(fmtZ(&gb, "<span font_family=\"" ++ font_family ++ "\" size=\"300%\">{s}</span>", .{u[0..n]}) orelse "");
        } else self.glyph.setText(tr("(glyph unavailable: font not installed)").ptr);

        var db: [2048]u8 = undefined;
        var zb: [2200]u8 = undefined;
        self.detail.setText(fmtZ(&zb, "{s}", .{self.describe(&db, s)}) orelse "");

        self.showRelated(sel);

        if (self.pinned) |p| {
            const d = query.compare(self.ds.sounds[p], s);
            var names: [256]u8 = undefined;
            var w: std.Io.Writer = .fixed(&names);
            inline for (.{ .{ d.place, tr("place") }, .{ d.manner, tr("manner") }, .{ d.voicing, tr("voicing") }, .{ d.attested, tr("attested flag") } }) |item| {
                if (item[0]) w.print("{s}{s}", .{ if (w.end > 0) ", " else "", item[1] }) catch {};
            }
            var pb: [1024]u8 = undefined;
            var cb: [16]u8 = undefined;
            const cp = cpStr(&cb, self.ds.sounds[p].codepoint);
            const t = if (!d.any())
                i18n.fmt(&pb, tr("Compared with pinned {cp}: no differences in place, manner, voicing or attested flag."), .{ .cp = cp })
            else
                i18n.fmt(&pb, tr("Compared with pinned {cp}: differs in {dims}."), .{ .cp = cp, .dims = w.buffered() });
            self.pin_status.setText(t.ptr);
        } else self.pin_status.setText("");
    }

    /// One line per dimension: sounds sharing the other two dimensions. Says "none" or lists several
    /// (at most 6) instead of choosing one.
    fn showRelated(self: *Browser, sel: u32) void {
        var out: [3072]u8 = undefined;
        var w: std.Io.Writer = .fixed(&out);
        inline for (.{ .{ query.Dimension.place, tr("Other place") }, .{ query.Dimension.manner, tr("Other manner") }, .{ query.Dimension.voicing, tr("Other voicing") } }) |item| {
            const rel = query.related(self.gpa, self.ds, sel, item[0]) catch &.{};
            defer if (rel.len > 0) self.gpa.free(rel);
            var hb: [256]u8 = undefined;
            w.writeAll(i18n.fmt(&hb, tr("{dimension}, same other two: "), .{ .dimension = item[1] })) catch {};
            if (rel.len == 0) w.writeAll(tr("none in this dataset")) catch {};
            for (rel[0..@min(rel.len, 6)], 0..) |ri, k| {
                const r = self.ds.sounds[ri];
                w.print("{s}U+{X:0>4} {s} ({s})", .{ if (k > 0) "; " else "", r.codepoint, r.typing_code, query.dimensionValue(r, item[0]) }) catch {};
            }
            if (rel.len > 6) {
                var mb: [128]u8 = undefined;
                w.writeAll(i18n.fmt(&mb, tr("; and {count} more"), .{ .count = rel.len - 6 })) catch {};
            }
            w.writeAll("\n") catch {};
        }
        var z: [3200]u8 = undefined;
        self.related.setText(fmtZ(&z, "{s}", .{w.buffered()}) orelse "");
    }

    fn onPin(_: *gtk.Button, self: *Browser) callconv(.c) void {
        self.pinned = self.selected;
        self.showDetail();
    }
    fn onUnpin(_: *gtk.Button, self: *Browser) callconv(.c) void {
        self.pinned = null;
        self.showDetail();
    }

    fn onCopyGlyph(btn: *gtk.Button, self: *Browser) callconv(.c) void {
        const sel = self.selected orelse return;
        var u: [5]u8 = std.mem.zeroes([5]u8);
        _ = std.unicode.utf8Encode(self.ds.sounds[sel].codepoint, u[0..4]) catch return;
        btn.as(gtk.Widget).getClipboard().setText(@ptrCast(&u));
    }

    fn onCopyDescription(btn: *gtk.Button, self: *Browser) callconv(.c) void {
        const sel = self.selected orelse return;
        var db: [2048]u8 = undefined;
        var zb: [2200]u8 = undefined;
        const z = fmtZ(&zb, "{s}", .{self.describe(&db, self.ds.sounds[sel])}) orelse return;
        btn.as(gtk.Widget).getClipboard().setText(z.ptr);
    }
};

fn fontPresent(widget: *gtk.Widget) bool {
    const ctx = widget.getPangoContext();
    const map = ctx.getFontMap() orelse return false;
    return map.getFamily(font_family) != null;
}

fn label(text: [:0]const u8) *gtk.Label {
    const l = gtk.Label.new(text.ptr);
    l.setXalign(0);
    l.setWrap(1);
    return l;
}

fn addButton(box: *gtk.Box, text: [:0]const u8, cb: *const fn (*gtk.Button, *Browser) callconv(.c) void, self: *Browser) void {
    const b = gtk.Button.newWithLabel(text.ptr);
    _ = gtk.Button.signals.clicked.connect(b, *Browser, cb, self, .{});
    box.append(b.as(gtk.Widget));
}

/// `U+E000` style text for a codepoint; not translated.
fn cpStr(buf: []u8, cp: anytype) []const u8 {
    return std.fmt.bufPrint(buf, "U+{X:0>4}", .{cp}) catch "";
}

fn fmtZ(buf: []u8, comptime f: []const u8, args: anytype) ?[:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch null;
}
