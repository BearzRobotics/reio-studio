// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! Transcription workspace model (SPECS 7.3): parallel tracks (ordinary text, IPA, RE_iO, plus a
//! note) aligned by segment, with undo/redo, search, typing-code conversion, a versioned UTF-8
//! JSON project format and plain-text / CSV export.
//!
//! Nothing here converts between tracks automatically: the tracks are user input. User text is
//! stored byte for byte (no Unicode normalization, combining marks kept). Typing codes are
//! converted only through the loaded dataset; tokens that do not resolve are kept verbatim and
//! reported, never guessed.
//!
//! Ownership: a `Transcript` owns all its strings (allocated with the allocator given to `init`).

const std = @import("std");
const dataset = @import("dataset.zig");

pub const Column = enum(u2) { text, ipa, reio, note };
pub const column_count = 4;

pub const max_file_bytes = 8 * 1024 * 1024;
pub const max_segments = 100_000;
pub const max_cell_bytes = 64 * 1024;
pub const undo_limit = 200;

pub const format_name = "reio-studio-transcript";
pub const format_version: u32 = 1;

pub const Error = error{ CellTooLong, TooManySegments, OutOfBounds, OutOfMemory };

/// One aligned unit: one string per track. Strings are owned.
pub const Segment = struct {
    cols: [column_count][]u8,

    fn empty() Segment {
        return .{ .cols = .{ &.{}, &.{}, &.{}, &.{} } };
    }

    fn clone(self: Segment, gpa: std.mem.Allocator) !Segment {
        var out = empty();
        errdefer out.free(gpa);
        for (self.cols, 0..) |c, i| out.cols[i] = try gpa.dupe(u8, c);
        return out;
    }

    fn free(self: Segment, gpa: std.mem.Allocator) void {
        for (self.cols) |c| if (c.len > 0) gpa.free(c);
    }
};

const Snapshot = []Segment;

fn cloneAll(gpa: std.mem.Allocator, segs: []const Segment) !Snapshot {
    const out = try gpa.alloc(Segment, segs.len);
    var done: usize = 0;
    errdefer {
        for (out[0..done]) |s| s.free(gpa);
        gpa.free(out);
    }
    for (segs, 0..) |s, i| {
        out[i] = try s.clone(gpa);
        done += 1;
    }
    return out;
}

fn freeAll(gpa: std.mem.Allocator, snap: Snapshot) void {
    for (snap) |s| s.free(gpa);
    gpa.free(snap);
}

pub const Transcript = struct {
    gpa: std.mem.Allocator,
    title: []u8,
    segments: std.ArrayList(Segment),
    undo_stack: std.ArrayList(Snapshot),
    redo_stack: std.ArrayList(Snapshot),
    /// Unsaved changes since creation, load or `markSaved`.
    dirty: bool = false,
    /// Cell edited by the last undo-recorded edit; further typing in the same cell merges into
    /// one undo step.
    last_edit: ?struct { seg: usize, col: Column } = null,

    pub fn init(gpa: std.mem.Allocator) Transcript {
        return .{ .gpa = gpa, .title = &.{}, .segments = .empty, .undo_stack = .empty, .redo_stack = .empty };
    }

    pub fn deinit(self: *Transcript) void {
        for (self.segments.items) |s| s.free(self.gpa);
        self.segments.deinit(self.gpa);
        for (self.undo_stack.items) |s| freeAll(self.gpa, s);
        self.undo_stack.deinit(self.gpa);
        self.clearRedo();
        self.redo_stack.deinit(self.gpa);
        if (self.title.len > 0) self.gpa.free(self.title);
        self.* = undefined;
    }

    pub fn markSaved(self: *Transcript) void {
        self.dirty = false;
    }

    pub fn canUndo(self: *const Transcript) bool {
        return self.undo_stack.items.len > 0;
    }
    pub fn canRedo(self: *const Transcript) bool {
        return self.redo_stack.items.len > 0;
    }

    fn clearRedo(self: *Transcript) void {
        for (self.redo_stack.items) |s| freeAll(self.gpa, s);
        self.redo_stack.clearRetainingCapacity();
    }

    /// Saves the current segments as an undo step (called before a change).
    fn pushUndo(self: *Transcript) !void {
        const snap = try cloneAll(self.gpa, self.segments.items);
        errdefer freeAll(self.gpa, snap);
        if (self.undo_stack.items.len >= undo_limit) {
            freeAll(self.gpa, self.undo_stack.orderedRemove(0));
        }
        try self.undo_stack.append(self.gpa, snap);
        self.clearRedo();
    }

    pub fn setTitle(self: *Transcript, title: []const u8) Error!void {
        if (title.len > max_cell_bytes) return error.CellTooLong;
        const copy = try self.gpa.dupe(u8, title);
        if (self.title.len > 0) self.gpa.free(self.title);
        self.title = copy;
        self.dirty = true;
    }

    /// Sets one cell. Consecutive edits of the same cell form one undo step.
    pub fn setCell(self: *Transcript, seg: usize, col: Column, text: []const u8) Error!void {
        if (seg >= self.segments.items.len) return error.OutOfBounds;
        if (text.len > max_cell_bytes) return error.CellTooLong;
        const cur = self.segments.items[seg].cols[@backingInt(col)];
        if (std.mem.eql(u8, cur, text)) return;
        const merge = if (self.last_edit) |l| l.seg == seg and l.col == col and self.canUndo() else false;
        const copy = try self.gpa.dupe(u8, text);
        errdefer self.gpa.free(copy);
        if (!merge) try self.pushUndo();
        const slot = &self.segments.items[seg].cols[@backingInt(col)];
        if (slot.len > 0) self.gpa.free(slot.*);
        slot.* = copy;
        self.last_edit = .{ .seg = seg, .col = col };
        self.dirty = true;
    }

    /// Inserts an empty segment at `at` (0..len).
    pub fn insertSegment(self: *Transcript, at: usize) Error!void {
        if (at > self.segments.items.len) return error.OutOfBounds;
        if (self.segments.items.len >= max_segments) return error.TooManySegments;
        try self.pushUndo();
        try self.segments.insert(self.gpa, at, Segment.empty());
        self.last_edit = null;
        self.dirty = true;
    }

    pub fn deleteSegment(self: *Transcript, at: usize) Error!void {
        if (at >= self.segments.items.len) return error.OutOfBounds;
        try self.pushUndo();
        self.segments.orderedRemove(at).free(self.gpa);
        self.last_edit = null;
        self.dirty = true;
    }

    fn swapIn(self: *Transcript, snap: Snapshot) void {
        for (self.segments.items) |s| s.free(self.gpa);
        self.segments.clearRetainingCapacity();
        // Capacity is reserved by the caller, so this cannot fail.
        self.segments.appendSliceAssumeCapacity(snap);
        self.gpa.free(snap);
        self.last_edit = null;
        self.dirty = true;
    }

    pub fn undo(self: *Transcript) Error!void {
        if (self.undo_stack.items.len == 0) return;
        const cur = try cloneAll(self.gpa, self.segments.items);
        errdefer freeAll(self.gpa, cur);
        try self.redo_stack.append(self.gpa, cur);
        const snap = self.undo_stack.pop().?;
        self.segments.ensureTotalCapacity(self.gpa, snap.len) catch {
            // Roll back: nothing has been consumed yet except the stack pops.
            self.undo_stack.appendAssumeCapacity(snap);
            freeAll(self.gpa, self.redo_stack.pop().?);
            return error.OutOfMemory;
        };
        self.swapIn(snap);
    }

    pub fn redo(self: *Transcript) Error!void {
        if (self.redo_stack.items.len == 0) return;
        const cur = try cloneAll(self.gpa, self.segments.items);
        errdefer freeAll(self.gpa, cur);
        try self.undo_stack.append(self.gpa, cur);
        const snap = self.redo_stack.pop().?;
        self.segments.ensureTotalCapacity(self.gpa, snap.len) catch {
            self.redo_stack.appendAssumeCapacity(snap);
            freeAll(self.gpa, self.undo_stack.pop().?);
            return error.OutOfMemory;
        };
        self.swapIn(snap);
    }

    pub const Hit = struct { seg: usize, col: Column };

    /// First cell at or after (`from_seg`, `from_col`) containing `needle` (ASCII case-insensitive
    /// for ASCII letters; other bytes compare exactly), scanning segments then tracks.
    pub fn find(self: *const Transcript, needle: []const u8, from_seg: usize, from_col: Column) ?Hit {
        if (needle.len == 0) return null;
        var seg = from_seg;
        var col: usize = @backingInt(from_col);
        while (seg < self.segments.items.len) : (seg += 1) {
            while (col < column_count) : (col += 1) {
                if (std.ascii.findIgnoreCase(self.segments.items[seg].cols[col], needle) != null)
                    return .{ .seg = seg, .col = @fromBackingInt(@intCast(col)) };
            }
            col = 0;
        }
        return null;
    }
};

// ---- typing codes ----

pub const Converted = struct {
    /// Input with each recognized typing code replaced by its glyph. Owned.
    text: []u8,
    /// Tokens that matched no typing code (kept verbatim in `text`). Slices borrow `input`.
    unresolved: [][]const u8,

    pub fn deinit(self: Converted, gpa: std.mem.Allocator) void {
        gpa.free(self.text);
        gpa.free(self.unresolved);
    }
};

/// Replaces whitespace-separated tokens that equal a typing code of `ds` with that sound's
/// codepoint. Whitespace is preserved exactly. Unknown tokens stay as typed and are reported.
pub fn convertTypingCodes(gpa: std.mem.Allocator, ds: *const dataset.Dataset, input: []const u8) std.mem.Allocator.Error!Converted {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    var bad: std.ArrayList([]const u8) = .empty;
    errdefer bad.deinit(gpa);
    var i: usize = 0;
    while (i < input.len) {
        const ws = std.ascii.isWhitespace(input[i]);
        var j = i;
        while (j < input.len and std.ascii.isWhitespace(input[j]) == ws) j += 1;
        const tok = input[i..j];
        if (ws) {
            try out.appendSlice(gpa, tok);
        } else if (lookup(ds, tok)) |cp| {
            var u: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(cp, &u) catch unreachable; // dataset codepoints are validated scalars
            try out.appendSlice(gpa, u[0..n]);
        } else {
            try out.appendSlice(gpa, tok);
            try bad.append(gpa, tok);
        }
        i = j;
    }
    return .{ .text = try out.toOwnedSlice(gpa), .unresolved = try bad.toOwnedSlice(gpa) };
}

fn lookup(ds: *const dataset.Dataset, code: []const u8) ?u21 {
    for (ds.sounds) |s| if (std.mem.eql(u8, s.typing_code, code)) return s.codepoint;
    return null;
}

// ---- project file (JSON, version 1) ----

pub const DatasetRef = struct {
    /// Where the dataset came from (a label or path as shown to the user).
    source: []const u8,
    /// Lowercase hex SHA-256 of the dataset bytes, or empty if unknown.
    sha256: []const u8,
};

const JsonSegment = struct { text: []const u8 = "", ipa: []const u8 = "", reio: []const u8 = "", note: []const u8 = "" };
const JsonFile = struct {
    format: []const u8,
    version: u32,
    title: []const u8 = "",
    dataset: struct { source: []const u8 = "", sha256: []const u8 = "" } = .{},
    segments: []const JsonSegment = &.{},
};

pub fn hexChecksum(sum: [32]u8) [64]u8 {
    return std.fmt.bytesToHex(sum, .lower);
}

/// Serializes to the native project format. Caller frees. Key order is fixed.
pub fn toJson(gpa: std.mem.Allocator, t: *const Transcript, ref: DatasetRef) std.mem.Allocator.Error![]u8 {
    const segs = try gpa.alloc(JsonSegment, t.segments.items.len);
    defer gpa.free(segs);
    for (t.segments.items, segs) |s, *o| o.* = .{ .text = s.cols[0], .ipa = s.cols[1], .reio = s.cols[2], .note = s.cols[3] };
    const file: JsonFile = .{
        .format = format_name,
        .version = format_version,
        .title = t.title,
        .dataset = .{ .source = ref.source, .sha256 = ref.sha256 },
        .segments = segs,
    };
    return std.json.Stringify.valueAlloc(gpa, file, .{ .whitespace = .indent_2 });
}

pub const LoadError = error{ TooLarge, InvalidJson, WrongFormat, UnsupportedVersion, InvalidUtf8, TooManySegments, CellTooLong, OutOfMemory };

pub const Loaded = struct {
    transcript: Transcript,
    /// Dataset the project was made against (owned copies).
    dataset_source: []u8,
    dataset_sha256: []u8,

    pub fn deinit(self: *Loaded) void {
        const gpa = self.transcript.gpa;
        self.transcript.deinit();
        gpa.free(self.dataset_source);
        gpa.free(self.dataset_sha256);
    }

    /// True when the project records a checksum and it differs from `ds`'s (glyph meanings may
    /// have changed). An empty recorded checksum counts as unknown, not a match.
    pub fn datasetMismatch(self: *const Loaded, ds: *const dataset.Dataset) bool {
        const want = hexChecksum(ds.checksum);
        return !std.mem.eql(u8, self.dataset_sha256, &want);
    }
};

pub fn fromJson(gpa: std.mem.Allocator, bytes: []const u8) LoadError!Loaded {
    if (bytes.len > max_file_bytes) return error.TooLarge;
    if (!std.unicode.utf8ValidateSlice(bytes)) return error.InvalidUtf8;
    var parsed = std.json.parseFromSlice(JsonFile, gpa, bytes, .{ .ignore_unknown_fields = true }) catch |e| switch (e) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.InvalidJson,
    };
    defer parsed.deinit();
    const f = parsed.value;
    if (!std.mem.eql(u8, f.format, format_name)) return error.WrongFormat;
    if (f.version != format_version) return error.UnsupportedVersion;
    if (f.segments.len > max_segments) return error.TooManySegments;
    if (f.title.len > max_cell_bytes) return error.CellTooLong;

    var t = Transcript.init(gpa);
    errdefer t.deinit();
    t.title = try gpa.dupe(u8, f.title);
    if (t.title.len == 0) { // dupe of "" allocates nothing meaningful; keep the "no allocation" invariant
        gpa.free(t.title);
        t.title = &.{};
    }
    try t.segments.ensureTotalCapacity(gpa, f.segments.len);
    for (f.segments) |js| {
        const cols = [_][]const u8{ js.text, js.ipa, js.reio, js.note };
        for (cols) |c| if (c.len > max_cell_bytes) return error.CellTooLong;
        var seg = Segment.empty();
        errdefer seg.free(gpa);
        for (cols, 0..) |c, i| seg.cols[i] = if (c.len == 0) &.{} else try gpa.dupe(u8, c);
        t.segments.appendAssumeCapacity(seg);
    }
    const src = try gpa.dupe(u8, f.dataset.source);
    errdefer gpa.free(src);
    const sum = try gpa.dupe(u8, f.dataset.sha256);
    return .{ .transcript = t, .dataset_source = src, .dataset_sha256 = sum };
}

// ---- exports ----

/// Plain text: for each segment the non-empty tracks, one per line, prefixed with a label;
/// segments separated by a blank line. Caller frees.
pub fn toPlainText(gpa: std.mem.Allocator, t: *const Transcript) std.mem.Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    const labels = [_][]const u8{ "Text", "IPA", "RE_iO", "Note" };
    for (t.segments.items, 0..) |s, i| {
        if (i > 0) try out.append(gpa, '\n');
        for (s.cols, labels) |c, l| if (c.len > 0) {
            try out.appendSlice(gpa, l);
            try out.appendSlice(gpa, ": ");
            try out.appendSlice(gpa, c);
            try out.append(gpa, '\n');
        };
    }
    return out.toOwnedSlice(gpa);
}

/// CSV with header `text,ipa,reio,note`, RFC 4180 quoting, LF line ends. Caller frees.
pub fn toCsv(gpa: std.mem.Allocator, t: *const Transcript) std.mem.Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    try out.appendSlice(gpa, "text,ipa,reio,note\n");
    for (t.segments.items) |s| {
        for (s.cols, 0..) |c, i| {
            if (i > 0) try out.append(gpa, ',');
            try out.append(gpa, '"');
            for (c) |b| {
                if (b == '"') try out.append(gpa, '"');
                try out.append(gpa, b);
            }
            try out.append(gpa, '"');
        }
        try out.append(gpa, '\n');
    }
    return out.toOwnedSlice(gpa);
}

// ---- tests ----

const t_ = std.testing;

fn loadValid() !dataset.Dataset {
    var d: dataset.Diagnostic = .{};
    return dataset.parse(t_.allocator, @embedFile("fixture-valid"), &d);
}

test "edit, coalesce, undo and redo" {
    var t = Transcript.init(t_.allocator);
    defer t.deinit();
    try t.insertSegment(0);
    try t.setCell(0, .text, "h");
    try t.setCell(0, .text, "he");
    try t.setCell(0, .text, "hel"); // merged into one step
    try t_.expectEqual(@as(usize, 2), t.undo_stack.items.len);
    try t.undo();
    try t_.expectEqualStrings("", t.segments.items[0].cols[0]);
    try t.redo();
    try t_.expectEqualStrings("hel", t.segments.items[0].cols[0]);
    try t.undo();
    try t.undo(); // undoes the insert
    try t_.expectEqual(@as(usize, 0), t.segments.items.len);
    try t_.expect(!t.canUndo() and t.canRedo());
    try t.insertSegment(0); // a new edit clears redo
    try t_.expect(!t.canRedo());
}

test "different cells are separate undo steps; bounds and limits" {
    var t = Transcript.init(t_.allocator);
    defer t.deinit();
    try t.insertSegment(0);
    try t.setCell(0, .text, "a");
    try t.setCell(0, .ipa, "b");
    try t_.expectEqual(@as(usize, 3), t.undo_stack.items.len);
    try t_.expectError(error.OutOfBounds, t.setCell(5, .text, "x"));
    try t_.expectError(error.OutOfBounds, t.insertSegment(9));
    const big = try t_.allocator.alloc(u8, max_cell_bytes + 1);
    defer t_.allocator.free(big);
    @memset(big, 'x');
    try t_.expectError(error.CellTooLong, t.setCell(0, .text, big));
}

test "undo history is bounded" {
    var t = Transcript.init(t_.allocator);
    defer t.deinit();
    var i: usize = 0;
    while (i < undo_limit + 20) : (i += 1) try t.insertSegment(0);
    try t_.expectEqual(@as(usize, undo_limit), t.undo_stack.items.len);
}

test "dirty flag" {
    var t = Transcript.init(t_.allocator);
    defer t.deinit();
    try t_.expect(!t.dirty);
    try t.insertSegment(0);
    try t_.expect(t.dirty);
    t.markSaved();
    try t.undo();
    try t_.expect(t.dirty);
}

test "typing codes: resolved, unresolved, whitespace kept" {
    var ds = try loadValid();
    defer ds.deinit();
    const c = try convertTypingCodes(t_.allocator, &ds, "s111  s221\tzzz s111");
    defer c.deinit(t_.allocator);
    try t_.expectEqualStrings("\u{F0000}  \u{F0003}\tzzz \u{F0000}", c.text);
    try t_.expectEqual(@as(usize, 1), c.unresolved.len);
    try t_.expectEqualStrings("zzz", c.unresolved[0]);
}

test "find across segments and tracks" {
    var t = Transcript.init(t_.allocator);
    defer t.deinit();
    try t.insertSegment(0);
    try t.insertSegment(1);
    try t.setCell(1, .ipa, "Hello");
    const h = t.find("hell", 0, .text).?;
    try t_.expectEqual(@as(usize, 1), h.seg);
    try t_.expect(h.col == .ipa);
    try t_.expect(t.find("nope", 0, .text) == null);
    try t_.expect(t.find("", 0, .text) == null);
}

test "JSON round trip preserves bytes, combining marks and dataset ref" {
    var t = Transcript.init(t_.allocator);
    defer t.deinit();
    try t.setTitle("T \"quoted\"");
    try t.insertSegment(0);
    try t.setCell(0, .text, "e\u{0301} caf\u{00E9}"); // combining acute and precomposed: both must survive
    try t.setCell(0, .reio, "\u{F0000}\u{F0001}");
    try t.setCell(0, .note, "line1\nline2");
    try t.insertSegment(1);
    const json = try toJson(t_.allocator, &t, .{ .source = "fixture", .sha256 = "abc" });
    defer t_.allocator.free(json);
    var l = try fromJson(t_.allocator, json);
    defer l.deinit();
    try t_.expectEqualStrings("T \"quoted\"", l.transcript.title);
    try t_.expectEqual(@as(usize, 2), l.transcript.segments.items.len);
    try t_.expectEqualStrings("e\u{0301} caf\u{00E9}", l.transcript.segments.items[0].cols[0]);
    try t_.expectEqualStrings("\u{F0000}\u{F0001}", l.transcript.segments.items[0].cols[2]);
    try t_.expectEqualStrings("line1\nline2", l.transcript.segments.items[0].cols[3]);
    try t_.expectEqualStrings("fixture", l.dataset_source);
    try t_.expect(!l.transcript.dirty);
}

test "dataset mismatch detection" {
    var ds = try loadValid();
    defer ds.deinit();
    const hex = hexChecksum(ds.checksum);
    var t = Transcript.init(t_.allocator);
    defer t.deinit();
    const same = try toJson(t_.allocator, &t, .{ .source = "x", .sha256 = &hex });
    defer t_.allocator.free(same);
    var l1 = try fromJson(t_.allocator, same);
    defer l1.deinit();
    try t_.expect(!l1.datasetMismatch(&ds));
    const other = try toJson(t_.allocator, &t, .{ .source = "x", .sha256 = "00" });
    defer t_.allocator.free(other);
    var l2 = try fromJson(t_.allocator, other);
    defer l2.deinit();
    try t_.expect(l2.datasetMismatch(&ds));
}

test "malformed project files are rejected" {
    try t_.expectError(error.InvalidJson, fromJson(t_.allocator, "{not json"));
    try t_.expectError(error.WrongFormat, fromJson(t_.allocator, "{\"format\":\"other\",\"version\":1}"));
    try t_.expectError(error.UnsupportedVersion, fromJson(t_.allocator, "{\"format\":\"reio-studio-transcript\",\"version\":2}"));
    try t_.expectError(error.InvalidJson, fromJson(t_.allocator, "{\"format\":\"reio-studio-transcript\",\"version\":1,\"segments\":[{\"text\":5}]}"));
    try t_.expectError(error.InvalidUtf8, fromJson(t_.allocator, "{\"format\":\"\xff\"}"));
}

test "exports" {
    var t = Transcript.init(t_.allocator);
    defer t.deinit();
    try t.insertSegment(0);
    try t.setCell(0, .text, "say \"hi\", ok");
    try t.setCell(0, .reio, "\u{F0000}");
    try t.insertSegment(1);
    try t.setCell(1, .ipa, "x");
    const txt = try toPlainText(t_.allocator, &t);
    defer t_.allocator.free(txt);
    try t_.expectEqualStrings("Text: say \"hi\", ok\nRE_iO: \u{F0000}\n\nIPA: x\n", txt);
    const csv = try toCsv(t_.allocator, &t);
    defer t_.allocator.free(csv);
    try t_.expectEqualStrings("text,ipa,reio,note\n\"say \"\"hi\"\", ok\",\"\",\"\u{F0000}\",\"\"\n\"\",\"x\",\"\",\"\"\n", csv);
}

test "documentation example parses (docs/manpages/reio-transcript.5.md)" {
    var l = try fromJson(t_.allocator, @embedFile("doc-transcript-example"));
    defer l.deinit();
    try t_.expectEqual(@as(usize, 1), l.transcript.segments.items.len);
    try t_.expectEqualStrings("Example (synthetic)", l.transcript.title);
}
