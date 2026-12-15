// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! Importer/validator for the upstream-shaped glyph CSV (17 columns; see
//! docs/data/upstream-reio-script.md). Transactional: any error rejects the whole input.
//!
//! Labels are carried verbatim. `voicing` is an upstream *inferred* label, not verified fact,
//! and `attested` is a source assertion, not proof (SPECS section 3).

const std = @import("std");
const csv = @import("csv.zig");

pub const max_input_bytes = 16 * 1024 * 1024;
pub const max_rows = 100_000;

/// Expected header of the upstream revision studied (commit 280cdc2). Exact match required;
/// a different header is rejected rather than guessed at.
pub const header = [_][]const u8{
    "codepoint",  "glyph",        "row",                "col",         "row_group",   "row_in_group",
    "col_group",  "col_in_group", "attested_in_speech", "has_ink",     "typing_code", "place_code",
    "place_name", "place_family", "manner",             "manner_code", "voicing",
};

pub const Sound = struct {
    codepoint: u21,
    glyph_id: []const u8,
    row: u32,
    col: u32,
    row_group: u32,
    row_in_group: u32,
    col_group: u32,
    col_in_group: u32,
    attested: bool,
    has_ink: bool,
    typing_code: []const u8,
    place_code: []const u8,
    place_name: []const u8,
    place_family: []const u8,
    manner: []const u8,
    manner_code: []const u8,
    /// Upstream label, unconfirmed by the designer.
    voicing: []const u8,
};

pub const Error = error{
    InputTooLarge,
    TooManyRows,
    InvalidCsv,
    HeaderMismatch,
    FieldCount,
    InvalidField,
    DuplicateKey,
    OutOfMemory,
};

/// Where and why an import failed. `message` is static or arena-free text.
pub const Diagnostic = struct {
    /// 1-based CSV record number (the header is record 1); 0 if not row-specific.
    record: usize = 0,
    field: []const u8 = "",
    message: []const u8 = "",
};

pub const Dataset = struct {
    arena: std.heap.ArenaAllocator,
    sounds: []const Sound,
    /// SHA-256 of the exact input bytes: identifies the revision a project was made against.
    checksum: [32]u8,

    pub fn deinit(self: *Dataset) void {
        self.arena.deinit();
    }

    /// Index of the sound with this codepoint, or null. Linear scan; indexing comes with the explorer.
    pub fn findCodepoint(self: *const Dataset, cp: u21) ?usize {
        for (self.sounds, 0..) |s, i| if (s.codepoint == cp) return i;
        return null;
    }
};

pub fn parse(gpa: std.mem.Allocator, input: []const u8, diag: *Diagnostic) Error!Dataset {
    diag.* = .{};
    if (input.len > max_input_bytes) {
        diag.message = "input exceeds size limit";
        return error.InputTooLarge;
    }
    var arena = std.heap.ArenaAllocator.init(gpa);
    errdefer arena.deinit();
    const a = arena.allocator();

    var reader = csv.Reader.init(input) catch |e| return csvFail(diag, 0, e);
    const hdr = (reader.next(a) catch |e| return csvFail(diag, reader.record, e)) orelse {
        diag.message = "empty input: no header";
        return error.HeaderMismatch;
    };
    if (hdr.len != header.len) {
        diag.record = 1;
        diag.message = "header column count differs from the studied upstream revision";
        return error.HeaderMismatch;
    }
    for (hdr, header) |got, want| if (!std.mem.eql(u8, got, want)) {
        diag.record = 1;
        diag.field = want;
        diag.message = "header column name or order differs from the studied upstream revision";
        return error.HeaderMismatch;
    };

    var sounds: std.ArrayList(Sound) = .empty;
    var seen_cp: std.AutoHashMapUnmanaged(u21, void) = .empty;
    var seen_code: std.StringHashMapUnmanaged(void) = .empty;
    while (reader.next(a) catch |e| return csvFail(diag, reader.record, e)) |f| {
        const rec = reader.record;
        if (sounds.items.len >= max_rows) {
            diag.record = rec;
            diag.message = "too many rows";
            return error.TooManyRows;
        }
        if (f.len != header.len) {
            diag.record = rec;
            diag.message = "wrong number of fields";
            return error.FieldCount;
        }
        const s: Sound = .{
            .codepoint = try codepoint(diag, rec, f[0]),
            .glyph_id = try nonEmpty(diag, rec, "glyph", f[1]),
            .row = try uint(diag, rec, "row", f[2]),
            .col = try uint(diag, rec, "col", f[3]),
            .row_group = try uint(diag, rec, "row_group", f[4]),
            .row_in_group = try uint(diag, rec, "row_in_group", f[5]),
            .col_group = try uint(diag, rec, "col_group", f[6]),
            .col_in_group = try uint(diag, rec, "col_in_group", f[7]),
            .attested = try yesNo(diag, rec, "attested_in_speech", f[8]),
            .has_ink = try yesNo(diag, rec, "has_ink", f[9]),
            .typing_code = try nonEmpty(diag, rec, "typing_code", f[10]),
            .place_code = f[11],
            .place_name = try nonEmpty(diag, rec, "place_name", f[12]),
            .place_family = f[13],
            .manner = try nonEmpty(diag, rec, "manner", f[14]),
            .manner_code = f[15],
            .voicing = try nonEmpty(diag, rec, "voicing", f[16]),
        };
        if ((try seen_cp.getOrPut(a, s.codepoint)).found_existing) {
            diag.record = rec;
            diag.field = "codepoint";
            diag.message = "duplicate codepoint";
            return error.DuplicateKey;
        }
        if ((try seen_code.getOrPut(a, s.typing_code)).found_existing) {
            diag.record = rec;
            diag.field = "typing_code";
            diag.message = "duplicate typing code";
            return error.DuplicateKey;
        }
        try sounds.append(a, s);
    }
    var sum: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(input, &sum, .{});
    return .{ .arena = arena, .sounds = try sounds.toOwnedSlice(a), .checksum = sum };
}

fn csvFail(diag: *Diagnostic, rec: usize, e: csv.Error) Error {
    diag.record = rec;
    diag.message = switch (e) {
        error.InvalidUtf8 => "input is not valid UTF-8",
        error.UnterminatedQuote => "unterminated quoted field",
        error.StrayQuote => "quote character in an unquoted field or text after a closing quote",
        error.OutOfMemory => return error.OutOfMemory,
    };
    return error.InvalidCsv;
}

fn bad(diag: *Diagnostic, rec: usize, field: []const u8, msg: []const u8) Error {
    diag.* = .{ .record = rec, .field = field, .message = msg };
    return error.InvalidField;
}

/// "U+" followed by 4 to 6 uppercase or lowercase hex digits; must be a Unicode scalar value.
fn codepoint(diag: *Diagnostic, rec: usize, s: []const u8) Error!u21 {
    if (s.len < 6 or s.len > 8 or !std.mem.startsWith(u8, s, "U+"))
        return bad(diag, rec, "codepoint", "expected U+XXXX to U+XXXXXX");
    const v = std.fmt.parseInt(u32, s[2..], 16) catch
        return bad(diag, rec, "codepoint", "not a hexadecimal number");
    if (v > 0x10FFFF or (v >= 0xD800 and v <= 0xDFFF))
        return bad(diag, rec, "codepoint", "not a Unicode scalar value");
    return @intCast(v);
}

fn uint(diag: *Diagnostic, rec: usize, field: []const u8, s: []const u8) Error!u32 {
    return std.fmt.parseInt(u32, s, 10) catch bad(diag, rec, field, "expected a non-negative integer");
}

fn yesNo(diag: *Diagnostic, rec: usize, field: []const u8, s: []const u8) Error!bool {
    if (std.mem.eql(u8, s, "yes")) return true;
    if (std.mem.eql(u8, s, "no")) return false;
    return bad(diag, rec, field, "expected yes or no");
}

fn nonEmpty(diag: *Diagnostic, rec: usize, field: []const u8, s: []const u8) Error![]const u8 {
    if (s.len == 0) return bad(diag, rec, field, "must not be empty");
    return s;
}

const t = std.testing;

test "valid synthetic fixture" {
    var d: Diagnostic = .{};
    var ds = try parse(t.allocator, @embedFile("fixture-valid"), &d);
    defer ds.deinit();
    try t.expectEqual(@as(usize, 4), ds.sounds.len);
    try t.expectEqual(@as(u21, 0xF0000), ds.sounds[0].codepoint);
    try t.expect(ds.sounds[0].attested and !ds.sounds[1].attested);
    try t.expectEqual(@as(?usize, 2), ds.findCodepoint(0xF0002));
    try t.expectEqual(@as(?usize, null), ds.findCodepoint(0xE000));
}

test "quoted label is preserved exactly" {
    var d: Diagnostic = .{};
    var ds = try parse(t.allocator, @embedFile("fixture-quoted"), &d);
    defer ds.deinit();
    try t.expectEqualStrings("SYNTH, \"quoted\" place", ds.sounds[0].place_name);
}

test "duplicate codepoint reports record 4" {
    var d: Diagnostic = .{};
    try t.expectError(error.DuplicateKey, parse(t.allocator, @embedFile("fixture-duplicate-codepoint"), &d));
    try t.expectEqual(@as(usize, 4), d.record);
    try t.expectEqualStrings("codepoint", d.field);
}

test "bad codepoint reports record and field" {
    var d: Diagnostic = .{};
    try t.expectError(error.InvalidField, parse(t.allocator, @embedFile("fixture-bad-codepoint"), &d));
    try t.expectEqual(@as(usize, 3), d.record);
    try t.expectEqualStrings("codepoint", d.field);
}

test "short row" {
    var d: Diagnostic = .{};
    try t.expectError(error.FieldCount, parse(t.allocator, @embedFile("fixture-short-row"), &d));
    try t.expectEqual(@as(usize, 3), d.record);
}

test "invalid UTF-8" {
    var d: Diagnostic = .{};
    try t.expectError(error.InvalidCsv, parse(t.allocator, @embedFile("fixture-bad-utf8"), &d));
}

test "header and empty input" {
    var d: Diagnostic = .{};
    try t.expectError(error.HeaderMismatch, parse(t.allocator, "", &d));
    try t.expectError(error.HeaderMismatch, parse(t.allocator, "a,b\n", &d));
}

test "surrogate and out-of-range codepoints rejected" {
    var d: Diagnostic = .{};
    try t.expectError(error.InvalidField, codepointForTest("U+D800", &d));
    try t.expectError(error.InvalidField, codepointForTest("U+110000", &d));
    try t.expectEqual(@as(u21, 0x10FFFF), try codepointForTest("U+10FFFF", &d));
}

fn codepointForTest(s: []const u8, d: *Diagnostic) Error!u21 {
    return codepoint(d, 2, s);
}

test "bundled upstream dataset imports (commit 280cdc2)" {
    var d: Diagnostic = .{};
    var ds = try parse(t.allocator, @embedFile("bundled-csv"), &d);
    defer ds.deinit();
    try t.expectEqual(@as(usize, 2268), ds.sounds.len);
    var attested: usize = 0;
    for (ds.sounds) |s| attested += @intFromBool(s.attested);
    try t.expectEqual(@as(usize, 566), attested);
    try t.expectEqual(@as(u21, 0xE000), ds.sounds[0].codepoint);
    try t.expectEqual(@as(u21, 0xE8DB), ds.sounds[2267].codepoint);
}
