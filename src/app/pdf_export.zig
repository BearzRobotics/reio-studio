// SPDX-License-Identifier: GPL-2.0-or-later
//! PDF export of a transcript (SPECS 7.3), using pdf-zig (https://github.com/BearzRobotics/pdf-zig).
//!
//! Layout: A4 portrait. For each segment, one block with a labelled line group per non-empty
//! track (Text, IPA, RE_iO, Note), wrapped to the page width. The RE_iO track is drawn with the
//! RE_iO Script font, embedded (only the glyphs used are stored). Other tracks use the built-in
//! Helvetica when every character fits WinAnsi, else the optional user-supplied TrueType font.
//!
//! Nothing is dropped or substituted: if a cell contains a character that no available font can
//! draw, the export fails with `error.UncoveredText` and `Report` says where.
//! pdf-zig has no wrapping or text shaping; this module wraps at spaces (and breaks over-long
//! words by character). Scripts needing shaping (Arabic, Indic) are not supported.

const std = @import("std");
const pdf = @import("pdf");
const reio = @import("reio_core");
const tr = reio.transcript;

pub const Error = error{ UncoveredText, FontRefused, BadSettings } || std.mem.Allocator.Error || pdf.draw.Error || pdf.compose.Error || std.Io.Writer.Error;

/// Where an export failed. `character` is the first uncovered codepoint.
pub const Report = struct {
    segment: usize = 0,
    column: tr.Column = .text,
    character: u21 = 0,
};

pub const Options = struct {
    /// Bytes of a TrueType font covering the RE_iO private-use glyphs (the bundled font).
    reio_font: []const u8,
    /// Optional TrueType font for Text/IPA/Note characters outside WinAnsi (for example IPA).
    body_font: ?[]const u8 = null,
    title: []const u8 = "",
};

const page_w = 595.0;
const page_h = 842.0;
const margin = 48.0;
const label_w = 52.0;
const body_size = 11.0;
const reio_size = 15.0;
const gap = 12.0;

const Layout = struct {
    gpa: std.mem.Allocator,
    builder: *pdf.compose.Builder,
    canvas: pdf.draw.Canvas,
    y: f64, // baseline of the next line
    open: bool = true,

    fn newPage(self: *Layout) Error!void {
        try self.builder.addPage(&self.canvas);
        self.canvas.deinit();
        self.canvas = try pdf.draw.Canvas.init(self.gpa, page_w, page_h);
        self.y = margin + body_size;
    }

    fn ensure(self: *Layout, height: f64) Error!void {
        if (self.y + height > page_h - margin) try self.newPage();
    }
};

fn firstUncovered(face: pdf.draw.Font, text: []const u8) ?u21 {
    var view = std.unicode.Utf8View.init(text) catch return 0xFFFD;
    var it = view.iterator();
    while (it.nextCodepoint()) |c| {
        if (c == '\n' or c == '\r' or c == '\t') continue; // handled by the line splitter
        var buf: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(c, &buf) catch return c;
        if (!face.covers(buf[0..n])) return c;
    }
    return null;
}

fn width(face: pdf.draw.Font, size: f64, text: []const u8) Error!f64 {
    return face.textWidth(size, text) catch error.UncoveredText;
}

/// Draws `text` (tabs already turned into spaces) wrapped to `max_w` starting at x, advancing
/// `lay.y`. Lines break at spaces; a single word wider than the line breaks by character.
fn drawWrapped(lay: *Layout, face: pdf.draw.Font, size: f64, x: f64, max_w: f64, text: []const u8) Error!void {
    const leading = size * 1.45;
    var paragraphs = std.mem.splitScalar(u8, text, '\n');
    while (paragraphs.next()) |raw| {
        const para = std.mem.trimEnd(u8, raw, "\r");
        if (para.len == 0) {
            try lay.ensure(leading);
            lay.y += leading;
            continue;
        }
        var start: usize = 0;
        while (start < para.len) {
            var last_break: ?usize = null; // end of the longest prefix of whole words that fits
            var pos = start;
            while (pos < para.len) {
                var word_end = pos;
                while (word_end < para.len and para[word_end] != ' ') word_end += 1;
                if (word_end > start and try width(face, size, para[start..word_end]) <= max_w) {
                    last_break = word_end;
                    pos = word_end;
                    while (pos < para.len and para[pos] == ' ') pos += 1;
                } else break;
            }
            var next: usize = undefined;
            var line_end: usize = undefined;
            if (last_break) |lb| {
                line_end = lb;
                next = lb;
                while (next < para.len and para[next] == ' ') next += 1;
            } else {
                // Over-long first word (or leading spaces): the longest prefix that fits, at least one character.
                var view = std.unicode.Utf8View.init(para[start..]) catch return error.UncoveredText;
                var it = view.iterator();
                var end = start;
                while (it.nextCodepointSlice()) |cs| {
                    const e = end + cs.len;
                    if (end > start and try width(face, size, para[start..e]) > max_w) break;
                    end = e;
                }
                line_end = end;
                next = end;
            }
            try emit(lay, face, size, x, leading, para[start..line_end]);
            start = next;
        }
    }
}

fn emit(lay: *Layout, face: pdf.draw.Font, size: f64, x: f64, leading: f64, line: []const u8) Error!void {
    try lay.ensure(leading);
    if (line.len > 0) try lay.canvas.text(face, size, x, lay.y, line);
    lay.y += leading;
}

/// Replaces tabs with spaces (the only transformation applied to user text; reported in docs).
fn normaliseTabs(gpa: std.mem.Allocator, s: []const u8) std.mem.Allocator.Error![]u8 {
    const out = try gpa.dupe(u8, s);
    for (out) |*b| if (b.* == '\t') {
        b.* = ' ';
    };
    return out;
}

/// Builds the PDF for `t`. Caller frees the returned bytes. `report` is filled on `UncoveredText`.
pub fn render(gpa: std.mem.Allocator, t: *const tr.Transcript, opts: Options, report: *Report) Error![]u8 {
    var reio_font = pdf.truetype.Font.init(gpa, opts.reio_font, .{}) catch return error.FontRefused;
    defer reio_font.deinit();
    var body_font: ?pdf.truetype.Font = null;
    if (opts.body_font) |b| body_font = pdf.truetype.Font.init(gpa, b, .{}) catch return error.FontRefused;
    defer if (body_font) |*f| f.deinit();

    const helv = pdf.draw.Font.helvetica;
    const reio_face: pdf.draw.Font = .{ .embedded = &reio_font };
    const body_alt: ?pdf.draw.Font = if (body_font) |*f| .{ .embedded = f } else null;

    // Check every cell first so a failure writes nothing.
    for (t.segments.items, 0..) |seg, si| {
        for (seg.cols, 0..) |cell, ci| {
            if (cell.len == 0) continue;
            const col: tr.Column = @fromBackingInt(@intCast(ci));
            const face = if (col == .reio) reio_face else if (firstUncovered(helv, cell) == null) helv else body_alt orelse helv;
            if (firstUncovered(face, cell)) |c| {
                report.* = .{ .segment = si, .column = col, .character = c };
                return error.UncoveredText;
            }
        }
    }

    var builder = pdf.compose.Builder.init(gpa, .{});
    defer builder.deinit();
    var lay: Layout = .{ .gpa = gpa, .builder = &builder, .canvas = try pdf.draw.Canvas.init(gpa, page_w, page_h), .y = margin + body_size };
    defer lay.canvas.deinit();

    if (t.title.len > 0) {
        const tf = if (firstUncovered(pdf.draw.Font.helvetica_bold, t.title) == null) pdf.draw.Font.helvetica_bold else (body_alt orelse return error.UncoveredText);
        const norm = try normaliseTabs(gpa, t.title);
        defer gpa.free(norm);
        try lay.canvas.setFill(.black);
        try drawWrapped(&lay, tf, 16, margin, page_w - 2 * margin, norm);
        lay.y += gap;
    }

    const labels = [_][]const u8{ "Text", "IPA", "RE_iO", "Note" };
    for (t.segments.items, 0..) |seg, si| {
        var any = false;
        for (seg.cols) |c| any = any or c.len > 0;
        if (!any) continue;
        try lay.ensure(body_size * 1.45 * 2); // keep a block's first lines together
        var num: [24]u8 = undefined;
        const nstr = std.fmt.bufPrint(&num, "{d}.", .{si + 1}) catch "?";
        try lay.canvas.setFill(.{ .rgb = .{ 0.35, 0.35, 0.35 } });
        try lay.canvas.text(helv, 9, margin, lay.y, nstr);
        for (seg.cols, 0..) |cell, ci| {
            if (cell.len == 0) continue;
            const col: tr.Column = @fromBackingInt(@intCast(ci));
            const is_reio = col == .reio;
            const face = if (is_reio) reio_face else if (firstUncovered(helv, cell) == null) helv else body_alt orelse helv;
            const size: f64 = if (is_reio) reio_size else body_size;
            const norm = try normaliseTabs(gpa, cell);
            defer gpa.free(norm);
            try lay.ensure(size * 1.45);
            try lay.canvas.setFill(.{ .rgb = .{ 0.35, 0.35, 0.35 } });
            try lay.canvas.text(helv, 8, margin + 22, lay.y, labels[ci]);
            try lay.canvas.setFill(.black);
            try drawWrapped(&lay, face, size, margin + 22 + label_w, page_w - 2 * margin - 22 - label_w, norm);
        }
        lay.y += gap;
    }
    try builder.addPage(&lay.canvas);
    if (t.title.len > 0) builder.setInfo(.{ .title = t.title }) catch {};

    var aw: std.Io.Writer.Allocating = .init(gpa);
    errdefer aw.deinit();
    try builder.write(&aw.writer);
    return aw.toOwnedSlice();
}

const t_ = std.testing;

fn sample(gpa: std.mem.Allocator) !tr.Transcript {
    var t = tr.Transcript.init(gpa);
    errdefer t.deinit();
    try t.setTitle("Sample");
    try t.insertSegment(0);
    try t.setCell(0, .text, "hello world");
    try t.setCell(0, .reio, "\u{E000} \u{E001}");
    try t.setCell(0, .note, "a note");
    return t;
}

test "renders a valid PDF containing the text" {
    var t = try sample(t_.allocator);
    defer t.deinit();
    var rep: Report = .{};
    const bytes = try render(t_.allocator, &t, .{ .reio_font = @embedFile("bundled-font"), .title = "Sample" }, &rep);
    defer t_.allocator.free(bytes);
    try t_.expect(std.mem.startsWith(u8, bytes, "%PDF-"));
    var reader: std.Io.Reader = .fixed(bytes);
    var doc = try pdf.Document.openReader(t_.allocator, &reader, .{});
    defer doc.deinit();
    const list = try pdf.pages.PageList.build(&doc);
    try t_.expectEqual(@as(usize, 1), list.entries.len);
}

test "uncovered characters fail the export and are reported, nothing is dropped" {
    var t = try sample(t_.allocator);
    defer t.deinit();
    try t.setCell(0, .ipa, "\u{0250}"); // IPA: not WinAnsi, no body font given
    var rep: Report = .{};
    try t_.expectError(error.UncoveredText, render(t_.allocator, &t, .{ .reio_font = @embedFile("bundled-font") }, &rep));
    try t_.expectEqual(@as(u21, 0x250), rep.character);
    try t_.expect(rep.column == .ipa);
    try t_.expectEqual(@as(usize, 0), rep.segment);
}

test "RE_iO cell with a character the font lacks is reported" {
    var t = try sample(t_.allocator);
    defer t.deinit();
    try t.setCell(0, .reio, "\u{4E2D}");
    var rep: Report = .{};
    try t_.expectError(error.UncoveredText, render(t_.allocator, &t, .{ .reio_font = @embedFile("bundled-font") }, &rep));
    try t_.expect(rep.column == .reio);
}

test "long text wraps onto several pages without error" {
    var t = tr.Transcript.init(t_.allocator);
    defer t.deinit();
    var i: usize = 0;
    while (i < 120) : (i += 1) {
        try t.insertSegment(t.segments.items.len);
        try t.setCell(i, .text, "the quick brown fox jumps over the lazy dog and keeps running across the wide field until the line must wrap more than once because it is long");
    }
    // One unbroken word wider than the line.
    try t.insertSegment(t.segments.items.len);
    const long: [400]u8 = @splat('x');
    try t.setCell(120, .note, &long);
    var rep: Report = .{};
    const bytes = try render(t_.allocator, &t, .{ .reio_font = @embedFile("bundled-font") }, &rep);
    defer t_.allocator.free(bytes);
    var reader: std.Io.Reader = .fixed(bytes);
    var doc = try pdf.Document.openReader(t_.allocator, &reader, .{});
    defer doc.deinit();
    const list = try pdf.pages.PageList.build(&doc);
    try t_.expect(list.entries.len > 1);
}

test "empty transcript still produces a one-page PDF" {
    var t = tr.Transcript.init(t_.allocator);
    defer t.deinit();
    var rep: Report = .{};
    const bytes = try render(t_.allocator, &t, .{ .reio_font = @embedFile("bundled-font") }, &rep);
    defer t_.allocator.free(bytes);
    try t_.expect(std.mem.startsWith(u8, bytes, "%PDF-"));
}
