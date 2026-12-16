// SPDX-License-Identifier: GPL-2.0-or-later
//! The Characters tab: a character map for the RE_iO Script font. Every glyph of the loaded
//! dataset is shown in a scrolling grid; the search box narrows it by place, manner, voicing,
//! typing code or code point. Choosing a glyph shows its code point and description and offers
//! to copy it. Double-click (or Enter) adds a glyph to the "Copy box", so several characters
//! can be gathered and copied in one go, as in a system character map.
//!
//! Only dataset fields are shown; nothing is inferred about pronunciation. Choosing a glyph also
//! selects it for "Insert selected sound" in the Transcription tab. All GTK calls run on the main
//! thread. The dataset is borrowed.

const std = @import("std");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const reio = @import("reio_core");
const i18n = @import("i18n");
const tr = i18n.tr;
const Browser = @import("browser.zig").Browser;

const font_family = "RE_iO Script";

pub const CharmapView = struct {
    gpa: std.mem.Allocator,
    browser: *Browser,
    /// Path of the program's own copy of the font (to install from), if it could be written.
    font_path: ?[:0]const u8 = null,

    text_buf: [256]u8 = undefined,
    text_len: usize = 0,
    /// Dataset indices of the glyphs currently in the grid, in grid order.
    shown: []u32 = &.{},
    model: *gtk.StringList = undefined,
    selection: *gtk.SingleSelection = undefined,
    n_items: c_uint = 0,

    count: *gtk.Label = undefined,
    big: *gtk.Label = undefined,
    detail: *gtk.Label = undefined,
    box: *gtk.Entry = undefined,
    status: *gtk.Label = undefined,

    pub fn build(self: *CharmapView) *gtk.Box {
        const root = gtk.Box.new(.vertical, 6);
        const rw = root.as(gtk.Widget);
        rw.setMarginTop(6);
        rw.setMarginBottom(6);
        rw.setMarginStart(6);
        rw.setMarginEnd(6);

        const note = gtk.Label.new(tr("A character map for the RE_iO Script font. Choose a glyph to see its code point and description; double-click it (or press Enter) to add it to the Copy box below.").ptr);
        note.setXalign(0);
        note.setWrap(1);
        root.append(note.as(gtk.Widget));

        // Pasted glyphs are private-use characters: other programs draw them only with the font installed.
        var pb: [1024]u8 = undefined;
        const where = if (self.font_path) |p|
            i18n.fmt(&pb, tr("Font file to install: {path}"), .{ .path = p })
        else
            tr("Font file: in the \"fonts\" folder of the download, or from the link below.");
        var hb: [2048]u8 = undefined;
        const help = fmtOr(&hb, "", "{s}\n{s}", .{
            tr("To see pasted glyphs in other programs (Word, Notepad, a browser) the RE_iO Script font must be installed on this computer; this program draws them with its own copy and does not install anything. Windows: right-click the font file, then Install. Linux: copy it to ~/.local/share/fonts and run fc-cache -f."),
            where,
        });
        const hl = gtk.Label.new(help.ptr);
        hl.setXalign(0);
        hl.setWrap(1);
        hl.setSelectable(1);
        root.append(hl.as(gtk.Widget));
        const link = gtk.LinkButton.newWithLabel("https://github.com/BearzRobotics/reio-script", tr("The RE_iO Script font and data (upstream project, MIT licence)").ptr);
        link.as(gtk.Widget).setHalign(.start);
        root.append(link.as(gtk.Widget));

        const search = gtk.SearchEntry.new();
        search.as(gtk.Widget).setTooltipText(tr("Search by place, manner, voicing, typing code (for example a111) or code point (for example U+E000)").ptr);
        _ = gtk.SearchEntry.signals.search_changed.connect(search, *CharmapView, &onSearch, self, .{});
        root.append(search.as(gtk.Widget));

        self.count = gtk.Label.new("");
        self.count.setXalign(0);
        root.append(self.count.as(gtk.Widget));

        self.model = gtk.StringList.new(null);
        self.selection = gtk.SingleSelection.new(@ptrCast(self.model));
        self.selection.setAutoselect(0);
        self.selection.setCanUnselect(1);
        const factory = gtk.SignalListItemFactory.new();
        _ = gtk.SignalListItemFactory.signals.setup.connect(factory, *CharmapView, &onSetup, self, .{});
        _ = gtk.SignalListItemFactory.signals.bind.connect(factory, *CharmapView, &onBind, self, .{});
        const grid = gtk.GridView.new(@ptrCast(self.selection), @ptrCast(factory));
        grid.setMinColumns(4);
        grid.setMaxColumns(40);
        grid.setSingleClickActivate(0);
        grid.as(gtk.Widget).setTooltipText(tr("Glyphs of the RE_iO Script font").ptr);
        _ = gtk.GridView.signals.activate.connect(grid, *CharmapView, &onActivate, self, .{});
        _ = gobject.Object.signals.notify.connect(self.selection, *CharmapView, &onSelected, self, .{ .detail = "selected" });
        const sw = gtk.ScrolledWindow.new();
        sw.setChild(grid.as(gtk.Widget));
        sw.as(gtk.Widget).setVexpand(1);
        root.append(sw.as(gtk.Widget));

        const info = gtk.Box.new(.horizontal, 12);
        self.big = gtk.Label.new("");
        self.big.as(gtk.Widget).setSizeRequest(90, -1);
        info.append(self.big.as(gtk.Widget));
        self.detail = gtk.Label.new(tr("Select a glyph to see its properties.").ptr);
        self.detail.setXalign(0);
        self.detail.setWrap(1);
        self.detail.setSelectable(1);
        self.detail.as(gtk.Widget).setHexpand(1);
        info.append(self.detail.as(gtk.Widget));
        root.append(info.as(gtk.Widget));

        const row = gtk.Box.new(.horizontal, 6);
        row.append(self.button(tr("Copy character"), &onCopyChar).as(gtk.Widget));
        row.append(self.button(tr("Copy code point"), &onCopyCode).as(gtk.Widget));
        row.append(self.button(tr("Copy typing code"), &onCopyTyping).as(gtk.Widget));
        row.append(self.button(tr("Add to Copy box"), &onAdd).as(gtk.Widget));
        root.append(row.as(gtk.Widget));

        const boxrow = gtk.Box.new(.horizontal, 6);
        boxrow.append(gtk.Label.new(tr("Copy box:").ptr).as(gtk.Widget));
        self.box = gtk.Entry.new();
        self.box.as(gtk.Widget).setHexpand(1);
        self.box.as(gtk.Widget).setTooltipText(tr("Characters gathered here; you can also type or edit in it").ptr);
        boxrow.append(self.box.as(gtk.Widget));
        boxrow.append(self.button(tr("Copy all"), &onCopyBox).as(gtk.Widget));
        boxrow.append(self.button(tr("Clear"), &onClearBox).as(gtk.Widget));
        root.append(boxrow.as(gtk.Widget));

        self.status = gtk.Label.new("");
        self.status.setXalign(0);
        root.append(self.status.as(gtk.Widget));

        // The box's text uses the glyph font so what is gathered can be read.
        const prov = gtk.CssProvider.new();
        prov.loadFromString("entry.reio-charmap { font-family: \"" ++ font_family ++ "\", sans-serif; font-size: 150%; }\n" ++
            "label.reio-charmap-cell { font-family: \"" ++ font_family ++ "\", sans-serif; font-size: 200%; padding: 6px 4px; }");
        self.box.as(gtk.Widget).addCssClass("reio-charmap");
        gtk.StyleContext.addProviderForDisplay(rw.getDisplay(), @ptrCast(prov), gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);

        self.refill();
        return root;
    }

    pub fn deinit(self: *CharmapView) void {
        self.gpa.free(self.shown);
        self.shown = &.{};
    }

    fn button(self: *CharmapView, label: [:0]const u8, cb: *const fn (*gtk.Button, *CharmapView) callconv(.c) void) *gtk.Button {
        const b = gtk.Button.newWithLabel(label.ptr);
        _ = gtk.Button.signals.clicked.connect(b, *CharmapView, cb, self, .{});
        return b;
    }

    /// Rebuilds the grid for the current search text.
    fn refill(self: *CharmapView) void {
        const ds = self.browser.ds;
        const found = reio.query.search(self.gpa, ds, .{ .text = self.text_buf[0..self.text_len] }) catch {
            self.count.setText(tr("Out of memory while searching.").ptr);
            return;
        };
        self.gpa.free(self.shown);
        self.shown = found;

        // One 5-byte slot per glyph (UTF-8 of one code point plus NUL), then a NULL-terminated
        // pointer list; GTK copies the strings, so this scratch space is freed right after.
        var arena = std.heap.ArenaAllocator.init(self.gpa);
        defer arena.deinit();
        const a = arena.allocator();
        const slots = a.alloc([5]u8, found.len) catch return;
        const ptrs = a.alloc(?[*:0]const u8, found.len + 1) catch return;
        for (found, 0..) |si, i| {
            slots[i] = std.mem.zeroes([5]u8);
            _ = std.unicode.utf8Encode(ds.sounds[si].codepoint, slots[i][0..4]) catch {};
            ptrs[i] = @ptrCast(&slots[i]);
        }
        ptrs[found.len] = null;
        self.model.splice(0, self.n_items, @ptrCast(ptrs.ptr));
        self.n_items = @intCast(found.len);

        var buf: [256]u8 = undefined;
        self.count.setText(i18n.fmt(&buf, tr("Showing {shown} of {total} glyphs"), .{ .shown = found.len, .total = ds.sounds.len }).ptr);
        if (found.len == 0) self.detail.setText(tr("No glyph matches this search.").ptr);
    }

    fn selectedSound(self: *CharmapView) ?reio.dataset.Sound {
        const pos = self.selection.getSelected();
        if (pos >= self.shown.len) return null;
        return self.browser.ds.sounds[self.shown[pos]];
    }

    fn onSearch(entry: *gtk.SearchEntry, self: *CharmapView) callconv(.c) void {
        const text = std.mem.span(entry.as(gtk.Editable).getText());
        const n = @min(text.len, self.text_buf.len);
        @memcpy(self.text_buf[0..n], text[0..n]);
        self.text_len = n;
        self.big.setText("");
        self.detail.setText(tr("Select a glyph to see its properties.").ptr);
        self.refill();
    }

    fn onSetup(_: *gtk.SignalListItemFactory, obj: *gobject.Object, _: *CharmapView) callconv(.c) void {
        const item: *gtk.ListItem = @ptrCast(@alignCast(obj));
        const l = gtk.Label.new("");
        l.as(gtk.Widget).addCssClass("reio-charmap-cell");
        item.setChild(l.as(gtk.Widget));
    }

    fn onBind(_: *gtk.SignalListItemFactory, obj: *gobject.Object, self: *CharmapView) callconv(.c) void {
        const item: *gtk.ListItem = @ptrCast(@alignCast(obj));
        const child = item.getChild() orelse return;
        const label: *gtk.Label = @ptrCast(@alignCast(child));
        const so: *gtk.StringObject = @ptrCast(@alignCast(item.getItem() orelse return));
        label.setText(so.getString());
        const pos = item.getPosition();
        if (pos < self.shown.len) {
            var tb: [32]u8 = undefined;
            const s = self.browser.ds.sounds[self.shown[pos]];
            label.as(gtk.Widget).setTooltipText(fmtOr(&tb, "", "U+{X:0>4}  {s}", .{ s.codepoint, s.typing_code }).ptr);
        }
    }

    fn onSelected(_: *gtk.SingleSelection, _: *gobject.ParamSpec, self: *CharmapView) callconv(.c) void {
        const pos = self.selection.getSelected();
        if (pos >= self.shown.len) return;
        const si = self.shown[pos];
        self.browser.selected = si;
        const s = self.browser.ds.sounds[si];
        var u: [5]u8 = std.mem.zeroes([5]u8);
        _ = std.unicode.utf8Encode(s.codepoint, u[0..4]) catch {};
        var mb: [128]u8 = undefined;
        self.big.setMarkup(fmtOr(&mb, "", "<span font_family=\"" ++ font_family ++ "\" size=\"400%\">{s}</span>", .{std.mem.sliceTo(&u, 0)}).ptr);
        var cb: [16]u8 = undefined;
        const cp = fmtOr(&cb, "", "U+{X:0>4}", .{s.codepoint});
        var db: [2200]u8 = undefined;
        self.detail.setText(i18n.fmt(&db, tr("{cp}  ·  typing code {code}  ·  {place} / {manner} / {voicing} (voicing label from upstream, unconfirmed){attested}"), .{
            .cp = cp,
            .code = s.typing_code,
            .place = s.place_name,
            .manner = s.manner,
            .voicing = s.voicing,
            .attested = if (s.attested) tr("  ·  attested per upstream") else "",
        }).ptr);
        self.status.setText("");
    }

    fn onActivate(_: *gtk.GridView, pos: c_uint, self: *CharmapView) callconv(.c) void {
        self.addToBox(pos);
    }

    fn addToBox(self: *CharmapView, pos: c_uint) void {
        if (pos >= self.shown.len) return;
        var u: [5]u8 = std.mem.zeroes([5]u8);
        _ = std.unicode.utf8Encode(self.browser.ds.sounds[self.shown[pos]].codepoint, u[0..4]) catch return;
        const ed = self.box.as(gtk.Editable);
        var at: c_int = -1;
        ed.insertText(@ptrCast(&u), -1, &at);
    }

    fn copy(self: *CharmapView, btn: *gtk.Button, text: [*:0]const u8, what: [:0]const u8) void {
        btn.as(gtk.Widget).getClipboard().setText(text);
        var b: [256]u8 = undefined;
        self.status.setText(i18n.fmt(&b, tr("Copied {what}."), .{ .what = what }).ptr);
    }

    fn onCopyChar(btn: *gtk.Button, self: *CharmapView) callconv(.c) void {
        const s = self.selectedSound() orelse return self.status.setText(tr("Choose a glyph first.").ptr);
        var u: [5]u8 = std.mem.zeroes([5]u8);
        _ = std.unicode.utf8Encode(s.codepoint, u[0..4]) catch return;
        self.copy(btn, @ptrCast(&u), tr("the character"));
    }

    fn onCopyCode(btn: *gtk.Button, self: *CharmapView) callconv(.c) void {
        const s = self.selectedSound() orelse return self.status.setText(tr("Choose a glyph first.").ptr);
        var b: [16]u8 = undefined;
        self.copy(btn, fmtOr(&b, "", "U+{X:0>4}", .{s.codepoint}).ptr, tr("the code point"));
    }

    fn onCopyTyping(btn: *gtk.Button, self: *CharmapView) callconv(.c) void {
        const s = self.selectedSound() orelse return self.status.setText(tr("Choose a glyph first.").ptr);
        var b: [64]u8 = undefined;
        self.copy(btn, fmtOr(&b, "", "{s}", .{s.typing_code}).ptr, tr("the typing code"));
    }

    fn onAdd(_: *gtk.Button, self: *CharmapView) callconv(.c) void {
        const pos = self.selection.getSelected();
        if (pos >= self.shown.len) return self.status.setText(tr("Choose a glyph first.").ptr);
        self.addToBox(pos);
    }

    fn onCopyBox(btn: *gtk.Button, self: *CharmapView) callconv(.c) void {
        const text = self.box.as(gtk.Editable).getText();
        if (std.mem.span(text).len == 0) return self.status.setText(tr("The Copy box is empty.").ptr);
        self.copy(btn, text, tr("the Copy box text"));
    }

    fn onClearBox(_: *gtk.Button, self: *CharmapView) callconv(.c) void {
        self.box.as(gtk.Editable).setText("");
        self.status.setText("");
    }
};

fn fmtZ(buf: []u8, comptime f: []const u8, args: anytype) ?[:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch null;
}

fn fmtOr(buf: []u8, fallback: [:0]const u8, comptime f: []const u8, args: anytype) [:0]const u8 {
    return fmtZ(buf, f, args) orelse fallback;
}
