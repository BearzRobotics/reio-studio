// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! Sound atlas model (SPECS 7.2): a property grid built only from dataset fields. Rows are the
//! distinct `manner` values and columns the distinct `place_family` values, each in first-seen
//! dataset order. Cells count sounds; nothing is derived from the chart geometry (`row`, `col`),
//! and no articulation text is produced. Whatever the dataset does not provide is the caller's
//! to show as missing.

const std = @import("std");
const dataset = @import("dataset.zig");

pub const Grid = struct {
    gpa: std.mem.Allocator,
    /// Column labels (place families), borrowed from the dataset.
    families: [][]const u8,
    /// Row labels (manners), borrowed from the dataset.
    manners: [][]const u8,
    /// `manners.len * families.len` counts, row-major (manner, then family).
    counts: []u32,
    /// Same shape: how many of those upstream marks as attested.
    attested: []u32,

    pub fn deinit(self: *Grid) void {
        self.gpa.free(self.families);
        self.gpa.free(self.manners);
        self.gpa.free(self.counts);
        self.gpa.free(self.attested);
    }

    pub fn count(self: *const Grid, manner: usize, family: usize) u32 {
        return self.counts[manner * self.families.len + family];
    }

    pub fn attestedCount(self: *const Grid, manner: usize, family: usize) u32 {
        return self.attested[manner * self.families.len + family];
    }
};

fn indexOf(list: []const []const u8, v: []const u8) ?usize {
    for (list, 0..) |x, i| if (std.mem.eql(u8, x, v)) return i;
    return null;
}

/// Builds the grid, optionally only for one `voicing` label (upstream's unconfirmed label).
pub fn build(gpa: std.mem.Allocator, ds: *const dataset.Dataset, voicing: ?[]const u8) std.mem.Allocator.Error!Grid {
    var fams: std.ArrayList([]const u8) = .empty;
    errdefer fams.deinit(gpa);
    var mans: std.ArrayList([]const u8) = .empty;
    errdefer mans.deinit(gpa);
    for (ds.sounds) |s| {
        if (indexOf(fams.items, s.place_family) == null) try fams.append(gpa, s.place_family);
        if (indexOf(mans.items, s.manner) == null) try mans.append(gpa, s.manner);
    }
    const families = try fams.toOwnedSlice(gpa);
    errdefer gpa.free(families);
    const manners = try mans.toOwnedSlice(gpa);
    errdefer gpa.free(manners);
    const counts = try gpa.alloc(u32, families.len * manners.len);
    errdefer gpa.free(counts);
    const attested = try gpa.alloc(u32, families.len * manners.len);
    errdefer gpa.free(attested);
    @memset(counts, 0);
    @memset(attested, 0);
    for (ds.sounds) |s| {
        if (voicing) |v| if (!std.mem.eql(u8, s.voicing, v)) continue;
        const f = indexOf(families, s.place_family).?;
        const m = indexOf(manners, s.manner).?;
        counts[m * families.len + f] += 1;
        if (s.attested) attested[m * families.len + f] += 1;
    }
    return .{ .gpa = gpa, .families = families, .manners = manners, .counts = counts, .attested = attested };
}

/// Dataset indexes of the sounds in one cell, in dataset order. Caller frees.
pub fn cell(gpa: std.mem.Allocator, ds: *const dataset.Dataset, family: []const u8, manner: []const u8, voicing: ?[]const u8) std.mem.Allocator.Error![]u32 {
    var out: std.ArrayList(u32) = .empty;
    errdefer out.deinit(gpa);
    for (ds.sounds, 0..) |s, i| {
        if (!std.mem.eql(u8, s.place_family, family) or !std.mem.eql(u8, s.manner, manner)) continue;
        if (voicing) |v| if (!std.mem.eql(u8, s.voicing, v)) continue;
        try out.append(gpa, @intCast(i));
    }
    return out.toOwnedSlice(gpa);
}

test "grid counts match the dataset and cells list the same sounds" {
    const t = std.testing;
    const csv = @embedFile("fixture-valid");
    var diag: dataset.Diagnostic = .{};
    var ds = try dataset.parse(t.allocator, csv, &diag);
    defer ds.deinit();
    var g = try build(t.allocator, &ds, null);
    defer g.deinit();
    var total: u32 = 0;
    var att: u32 = 0;
    for (g.counts) |c| total += c;
    for (g.attested) |c| att += c;
    try t.expectEqual(@as(u32, @intCast(ds.sounds.len)), total);
    var want_att: u32 = 0;
    for (ds.sounds) |s| want_att += @intFromBool(s.attested);
    try t.expectEqual(want_att, att);
    for (g.manners, 0..) |m, mi| for (g.families, 0..) |f, fi| {
        const idx = try cell(t.allocator, &ds, f, m, null);
        defer t.allocator.free(idx);
        try t.expectEqual(g.count(mi, fi), @as(u32, @intCast(idx.len)));
    };
}

test "voicing filter narrows the grid" {
    const t = std.testing;
    var diag: dataset.Diagnostic = .{};
    var ds = try dataset.parse(t.allocator, @embedFile("fixture-valid"), &diag);
    defer ds.deinit();
    const v = ds.sounds[0].voicing;
    var g = try build(t.allocator, &ds, v);
    defer g.deinit();
    var total: u32 = 0;
    for (g.counts) |c| total += c;
    var want: u32 = 0;
    for (ds.sounds) |s| want += @intFromBool(std.mem.eql(u8, s.voicing, v));
    try t.expectEqual(want, total);
    var none = try build(t.allocator, &ds, "no-such-label");
    defer none.deinit();
    for (none.counts) |c| try t.expectEqual(@as(u32, 0), c);
}

test "bundled data: 2,268 sounds in the grid" {
    const t = std.testing;
    var diag: dataset.Diagnostic = .{};
    var ds = try dataset.parse(t.allocator, @embedFile("bundled-csv"), &diag);
    defer ds.deinit();
    var g = try build(t.allocator, &ds, null);
    defer g.deinit();
    var total: u32 = 0;
    for (g.counts) |c| total += c;
    try t.expectEqual(@as(u32, 2268), total);
}
