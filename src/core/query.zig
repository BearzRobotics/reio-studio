// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! Search, filter and compare over a loaded `Dataset` (SPECS 7.1). Pure functions over
//! borrowed data; results are indices into `Dataset.sounds`, in dataset order.
//!
//! Nothing here interprets labels: dimensions are compared as the exact strings the dataset
//! carries, and no IPA or phonetic meaning is inferred from grid position.

const std = @import("std");
const dataset = @import("dataset.zig");
const Sound = dataset.Sound;
const Dataset = dataset.Dataset;

pub const Dimension = enum { place, manner, voicing };

pub const AttestedFilter = enum { all, attested, not_attested };

pub const Filter = struct {
    /// Case-insensitive (ASCII) substring searched in place, manner, voicing, typing code,
    /// glyph id and place code, and in the codepoint written as `U+E000` or `e000`.
    /// Empty matches everything.
    text: []const u8 = "",
    attested: AttestedFilter = .all,
    place: ?[]const u8 = null,
    manner: ?[]const u8 = null,
    voicing: ?[]const u8 = null,
};

pub fn dimensionValue(s: Sound, d: Dimension) []const u8 {
    return switch (d) {
        .place => s.place_name,
        .manner => s.manner,
        .voicing => s.voicing,
    };
}

fn containsIgnoreCase(hay: []const u8, needle: []const u8) bool {
    return std.ascii.findIgnoreCase(hay, needle) != null;
}

pub fn matches(s: Sound, f: Filter) bool {
    switch (f.attested) {
        .all => {},
        .attested => if (!s.attested) return false,
        .not_attested => if (s.attested) return false,
    }
    if (f.place) |p| if (!std.mem.eql(u8, p, s.place_name)) return false;
    if (f.manner) |m| if (!std.mem.eql(u8, m, s.manner)) return false;
    if (f.voicing) |v| if (!std.mem.eql(u8, v, s.voicing)) return false;
    if (f.text.len == 0) return true;

    inline for (.{ s.place_name, s.manner, s.voicing, s.typing_code, s.glyph_id, s.place_code }) |field| {
        if (containsIgnoreCase(field, f.text)) return true;
    }
    var buf: [8]u8 = undefined;
    const hex = std.fmt.bufPrint(&buf, "U+{X:0>4}", .{s.codepoint}) catch unreachable;
    // "U+F0003" and bare "f0003" both work: try the full form and the digits alone.
    return containsIgnoreCase(hex, f.text) or containsIgnoreCase(hex[2..], f.text);
}

/// Indices of all matching sounds. Caller frees the slice.
pub fn search(gpa: std.mem.Allocator, ds: *const Dataset, f: Filter) std.mem.Allocator.Error![]u32 {
    var out: std.ArrayList(u32) = .empty;
    errdefer out.deinit(gpa);
    for (ds.sounds, 0..) |s, i| if (matches(s, f)) try out.append(gpa, @intCast(i));
    return out.toOwnedSlice(gpa);
}

/// Distinct values of a dimension in first-seen order (slices borrow from the dataset).
/// Caller frees the returned slice only.
pub fn distinct(gpa: std.mem.Allocator, ds: *const Dataset, d: Dimension) std.mem.Allocator.Error![][]const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    errdefer out.deinit(gpa);
    outer: for (ds.sounds) |s| {
        const v = dimensionValue(s, d);
        for (out.items) |seen| if (std.mem.eql(u8, seen, v)) continue :outer;
        try out.append(gpa, v);
    }
    return out.toOwnedSlice(gpa);
}

pub const Diff = struct {
    place: bool,
    manner: bool,
    voicing: bool,
    attested: bool,

    pub fn any(self: Diff) bool {
        return self.place or self.manner or self.voicing or self.attested;
    }
};

pub fn compare(a: Sound, b: Sound) Diff {
    return .{
        .place = !std.mem.eql(u8, a.place_name, b.place_name),
        .manner = !std.mem.eql(u8, a.manner, b.manner),
        .voicing = !std.mem.eql(u8, a.voicing, b.voicing),
        .attested = a.attested != b.attested,
    };
}

/// Sounds that share `base`'s other two dimensions and have `value` in `dim`
/// ("change one dimension, keep the others"). The result may be empty (no match) or hold
/// several (ambiguous): the caller must show that rather than guess. `base` itself is
/// included when its own value equals `value`.
pub fn withDimension(gpa: std.mem.Allocator, ds: *const Dataset, base: Sound, dim: Dimension, value: []const u8) std.mem.Allocator.Error![]u32 {
    var f: Filter = .{ .place = base.place_name, .manner = base.manner, .voicing = base.voicing };
    switch (dim) {
        .place => f.place = value,
        .manner => f.manner = value,
        .voicing => f.voicing = value,
    }
    return search(gpa, ds, f);
}

/// Sounds that share `base`'s other two dimensions but differ from it in `dim`
/// (`base` itself excluded). Empty means no such sound; several means ambiguous.
pub fn related(gpa: std.mem.Allocator, ds: *const Dataset, base_index: u32, dim: Dimension) std.mem.Allocator.Error![]u32 {
    const base = ds.sounds[base_index];
    var f: Filter = .{ .place = base.place_name, .manner = base.manner, .voicing = base.voicing };
    switch (dim) {
        .place => f.place = null,
        .manner => f.manner = null,
        .voicing => f.voicing = null,
    }
    var out: std.ArrayList(u32) = .empty;
    errdefer out.deinit(gpa);
    for (ds.sounds, 0..) |s, i| {
        if (i == base_index or !matches(s, f)) continue;
        try out.append(gpa, @intCast(i));
    }
    return out.toOwnedSlice(gpa);
}

const t = std.testing;

fn loadValid() !Dataset {
    var d: dataset.Diagnostic = .{};
    return dataset.parse(t.allocator, @embedFile("fixture-valid"), &d);
}

test "empty filter matches all; attested filter" {
    var ds = try loadValid();
    defer ds.deinit();
    const all = try search(t.allocator, &ds, .{});
    defer t.allocator.free(all);
    try t.expectEqual(@as(usize, 4), all.len);
    const att = try search(t.allocator, &ds, .{ .attested = .attested });
    defer t.allocator.free(att);
    try t.expectEqualSlices(u32, &.{ 0, 2 }, att);
    const not = try search(t.allocator, &ds, .{ .attested = .not_attested });
    defer t.allocator.free(not);
    try t.expectEqualSlices(u32, &.{ 1, 3 }, not);
}

test "text search: label, typing code, codepoint forms, case" {
    var ds = try loadValid();
    defer ds.deinit();
    inline for (.{
        .{ "SYNTH-PLACE-2", &[_]u32{ 1, 3 } },
        .{ "s121", &[_]u32{2} },
        .{ "U+F0003", &[_]u32{3} },
        .{ "f0001", &[_]u32{1} },
        .{ "voiceless", &[_]u32{ 2, 3 } },
        .{ "nothing-like-this", &[_]u32{} },
    }) |c| {
        const r = try search(t.allocator, &ds, .{ .text = c[0] });
        defer t.allocator.free(r);
        try t.expectEqualSlices(u32, c[1], r);
    }
}

test "dimension filters combine with text" {
    var ds = try loadValid();
    defer ds.deinit();
    const r = try search(t.allocator, &ds, .{ .voicing = "voiced", .text = "place-2" });
    defer t.allocator.free(r);
    try t.expectEqualSlices(u32, &.{1}, r);
}

test "distinct values keep first-seen order" {
    var ds = try loadValid();
    defer ds.deinit();
    const v = try distinct(t.allocator, &ds, .voicing);
    defer t.allocator.free(v);
    try t.expectEqual(@as(usize, 2), v.len);
    try t.expectEqualStrings("voiced", v[0]);
    try t.expectEqualStrings("voiceless", v[1]);
}

test "compare reports differing dimensions" {
    var ds = try loadValid();
    defer ds.deinit();
    const d = compare(ds.sounds[0], ds.sounds[3]);
    try t.expect(d.place and d.voicing and d.attested and !d.manner);
    try t.expect(!compare(ds.sounds[0], ds.sounds[0]).any());
}

test "change one dimension: single, none and ambiguous results" {
    var ds = try loadValid();
    defer ds.deinit();
    const one = try withDimension(t.allocator, &ds, ds.sounds[0], .voicing, "voiceless");
    defer t.allocator.free(one);
    try t.expectEqualSlices(u32, &.{2}, one);
    const none = try withDimension(t.allocator, &ds, ds.sounds[0], .voicing, "creaky");
    defer t.allocator.free(none);
    try t.expectEqual(@as(usize, 0), none.len);
    // Both manners are "SYNTH-manner": changing manner to it from row 0 keeps only row 0.
    const same = try withDimension(t.allocator, &ds, ds.sounds[0], .manner, "SYNTH-manner");
    defer t.allocator.free(same);
    try t.expectEqualSlices(u32, &.{0}, same);
}

test "related excludes the base sound" {
    var ds = try loadValid();
    defer ds.deinit();
    const v = try related(t.allocator, &ds, 0, .voicing);
    defer t.allocator.free(v);
    try t.expectEqualSlices(u32, &.{2}, v);
    // Row 0 and row 1 differ only in place (same manner, same voicing).
    const p = try related(t.allocator, &ds, 0, .place);
    defer t.allocator.free(p);
    try t.expectEqualSlices(u32, &.{1}, p);
    const m = try related(t.allocator, &ds, 0, .manner);
    defer t.allocator.free(m);
    try t.expectEqual(@as(usize, 0), m.len);
}
