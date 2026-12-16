// SPDX-License-Identifier: GPL-2.0-or-later
//! The Sound atlas tab (SPECS 7.2). A property grid (manner by place family, from dataset fields
//! only; never from chart geometry), a plain list of the chosen cell's sounds (the accessible
//! alternative to the grid), and a detail panel that says plainly which material is missing.
//! Selecting a sound here also selects it for "Insert selected sound" in the Transcription tab.
//! All GTK calls run on the main thread. The dataset is borrowed.

const std = @import("std");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const reio = @import("reio_core");
const Browser = @import("browser.zig").Browser;
const atlas = reio.atlas;

const font_family = "RE_iO Script";

const CellCtx = struct { view: *AtlasView, manner: usize, family: usize };

pub const AtlasView = struct {
    gpa: std.mem.Allocator,
    browser: *Browser,

    voicing_values: [][]const u8 = &.{},
    voicing: ?[]const u8 = null,
    grid: ?atlas.Grid = null,
    grid_widget: ?*gtk.Grid = null,
    holder: *gtk.Box = undefined,
    ctxs: []CellCtx = &.{},
    shown: []u32 = &.{},
    cell_title: *gtk.Label = undefined,
    list: *gtk.ListBox = undefined,
    detail: *gtk.Label = undefined,

    pub fn build(self: *AtlasView) !*gtk.Box {
        self.voicing_values = try reio.query.distinct(self.gpa, self.browser.ds, .voicing);
        const root = gtk.Box.new(.vertical, 6);
        const rw = root.as(gtk.Widget);
        rw.setMarginTop(6);
        rw.setMarginBottom(6);
        rw.setMarginStart(6);
        rw.setMarginEnd(6);

        const note = gtk.Label.new("Grid of sounds by manner (rows) and place family (columns), counted from the loaded dataset's own fields. The numbers are counts, not a phonetic chart. Choose a cell to list its sounds; the list below is the same information as text.");
        note.setXalign(0);
        note.setWrap(1);
        root.append(note.as(gtk.Widget));

        const bar = gtk.Box.new(.horizontal, 6);
        bar.append(gtk.Label.new("Voicing label (upstream, unconfirmed):").as(gtk.Widget));
        // GTK copies the strings, so the temporary copies live only until the dropdown exists.
        var tmp = std.heap.ArenaAllocator.init(self.gpa);
        defer tmp.deinit();
        var names: std.ArrayList(?[*:0]const u8) = .empty;
        defer names.deinit(self.gpa);
        try names.append(self.gpa, "Any");
        for (self.voicing_values) |v| try names.append(self.gpa, (try tmp.allocator().dupeSentinel(u8, v, 0)).ptr);
        try names.append(self.gpa, null);
        const dd = gtk.DropDown.newFromStrings(@ptrCast(names.items.ptr));
        _ = gobject.Object.signals.notify.connect(dd, *AtlasView, &onVoicing, self, .{ .detail = "selected" });
        bar.append(dd.as(gtk.Widget));
        root.append(bar.as(gtk.Widget));

        self.holder = gtk.Box.new(.vertical, 0);
        const gs = gtk.ScrolledWindow.new();
        gs.setChild(self.holder.as(gtk.Widget));
        gs.as(gtk.Widget).setVexpand(1);
        root.append(gs.as(gtk.Widget));

        self.cell_title = gtk.Label.new("No cell chosen.");
        self.cell_title.setXalign(0);
        root.append(self.cell_title.as(gtk.Widget));
        self.list = gtk.ListBox.new();
        _ = gtk.ListBox.signals.row_selected.connect(self.list, *AtlasView, &onRow, self, .{});
        const ls = gtk.ScrolledWindow.new();
        ls.setChild(self.list.as(gtk.Widget));
        ls.as(gtk.Widget).setVexpand(1);
        root.append(ls.as(gtk.Widget));

        self.detail = gtk.Label.new("Select a sound to see what is known and what is missing.");
        self.detail.setXalign(0);
        self.detail.setWrap(1);
        self.detail.setSelectable(1);
        root.append(self.detail.as(gtk.Widget));

        try self.rebuildGrid();
        return root;
    }

    pub fn deinit(self: *AtlasView) void {
        if (self.grid) |*g| g.deinit();
        self.gpa.free(self.voicing_values);
        self.gpa.free(self.ctxs);
        self.gpa.free(self.shown);
    }

    fn onVoicing(dd: *gtk.DropDown, _: *gobject.ParamSpec, self: *AtlasView) callconv(.c) void {
        const i = dd.getSelected();
        self.voicing = if (i == 0 or i > self.voicing_values.len) null else self.voicing_values[i - 1];
        self.rebuildGrid() catch {
            self.detail.setText("Out of memory while building the grid.");
        };
    }

    fn rebuildGrid(self: *AtlasView) !void {
        if (self.grid_widget) |w| self.holder.remove(w.as(gtk.Widget));
        self.grid_widget = null;
        if (self.grid) |*g| g.deinit();
        self.grid = null;
        self.gpa.free(self.ctxs);
        self.ctxs = &.{};
        self.clearList("No cell chosen.");

        var g = try atlas.build(self.gpa, self.browser.ds, self.voicing);
        errdefer g.deinit();
        const ctxs = try self.gpa.alloc(CellCtx, g.manners.len * g.families.len);
        self.ctxs = ctxs;
        const gw = gtk.Grid.new();
        gw.setColumnSpacing(4);
        gw.setRowSpacing(4);
        var buf: [1100]u8 = undefined;
        for (g.families, 0..) |f, fi| {
            const l = gtk.Label.new(fmtOr(&buf, "?", "{s}", .{f}).ptr);
            l.setWrap(1);
            l.setMaxWidthChars(10);
            gw.attach(l.as(gtk.Widget), @intCast(fi + 1), 0, 1, 1);
        }
        for (g.manners, 0..) |m, mi| {
            const l = gtk.Label.new(fmtOr(&buf, "?", "{s}", .{m}).ptr);
            l.setXalign(0);
            gw.attach(l.as(gtk.Widget), 0, @intCast(mi + 1), 1, 1);
            for (g.families, 0..) |_, fi| {
                const n = g.count(mi, fi);
                const label = if (n == 0) "–" else fmtOr(&buf, "?", "{d}", .{n});
                const b = gtk.Button.newWithLabel(label.ptr);
                var tb: [1200]u8 = undefined;
                b.as(gtk.Widget).setTooltipText(fmtOr(&tb, "cell", "{s} · {s}: {d} sounds, {d} marked attested by upstream", .{ m, g.families[fi], n, g.attestedCount(mi, fi) }).ptr);
                b.as(gtk.Widget).setSensitive(@intFromBool(n > 0));
                ctxs[mi * g.families.len + fi] = .{ .view = self, .manner = mi, .family = fi };
                _ = gtk.Button.signals.clicked.connect(b, *CellCtx, &onCell, &ctxs[mi * g.families.len + fi], .{});
                gw.attach(b.as(gtk.Widget), @intCast(fi + 1), @intCast(mi + 1), 1, 1);
            }
        }
        self.holder.append(gw.as(gtk.Widget));
        self.grid_widget = gw;
        self.grid = g;
    }

    fn clearList(self: *AtlasView, title: [:0]const u8) void {
        self.list.removeAll();
        self.gpa.free(self.shown);
        self.shown = &.{};
        self.cell_title.setText(title.ptr);
    }

    fn onCell(_: *gtk.Button, ctx: *CellCtx) callconv(.c) void {
        const self = ctx.view;
        const g = &(self.grid orelse return);
        const fam = g.families[ctx.family];
        const man = g.manners[ctx.manner];
        const idx = atlas.cell(self.gpa, self.browser.ds, fam, man, self.voicing) catch {
            self.detail.setText("Out of memory.");
            return;
        };
        self.list.removeAll();
        self.gpa.free(self.shown);
        self.shown = idx;
        var tb: [1200]u8 = undefined;
        self.cell_title.setText(fmtOr(&tb, "Cell", "{s} · {s}: {d} sounds", .{ man, fam, idx.len }).ptr);
        for (idx) |si| {
            const s = self.browser.ds.sounds[si];
            const row = gtk.Box.new(.horizontal, 8);
            var u: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(s.codepoint, &u) catch 0;
            var mb: [128]u8 = undefined;
            const gl = gtk.Label.new(null);
            gl.setMarkup(fmtOr(&mb, "", "<span font_family=\"" ++ font_family ++ "\" size=\"200%\">{s}</span>", .{u[0..n]}).ptr);
            row.append(gl.as(gtk.Widget));
            var lb: [1200]u8 = undefined;
            const tl = gtk.Label.new(fmtOr(&lb, "?", "U+{X:0>4}  {s}  {s}  {s}{s}", .{ s.codepoint, s.typing_code, s.place_name, s.voicing, if (s.attested) "  [attested per upstream]" else "" }).ptr);
            tl.setXalign(0);
            row.append(tl.as(gtk.Widget));
            self.list.append(row.as(gtk.Widget));
        }
    }

    fn onRow(_: *gtk.ListBox, row: ?*gtk.ListBoxRow, self: *AtlasView) callconv(.c) void {
        const r = row orelse return;
        const i: usize = @intCast(r.getIndex());
        if (i >= self.shown.len) return;
        const si = self.shown[i];
        self.browser.selected = si;
        const s = self.browser.ds.sounds[si];
        var buf: [2600]u8 = undefined;
        const text = fmtOr(&buf, "(too long to show)",
            \\U+{X:0>4} · typing code {s} · place: {s} · place family: {s} · manner: {s} · voicing: {s} (upstream label, unconfirmed)
            \\Source attestation: {s}
            \\Review status: not reviewed (no reviewed data is bundled)
            \\Articulation description: not available (no reviewed text)
            \\Diagram: not available
            \\Examples: not available
            \\Reference recordings: not available
            \\Citations: not available
            \\Selected for "Insert selected sound" in the Transcription tab.
        , .{ s.codepoint, s.typing_code, s.place_name, s.place_family, s.manner, s.voicing, if (s.attested) "marked attested by upstream (an assertion in the data, not verified here)" else "not marked attested by upstream" });
        self.detail.setText(text.ptr);
    }
};

fn fmtZ(buf: []u8, comptime f: []const u8, args: anytype) ?[:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch null;
}

fn fmtOr(buf: []u8, fallback: [:0]const u8, comptime f: []const u8, args: anytype) [:0]const u8 {
    return fmtZ(buf, f, args) orelse fallback;
}
