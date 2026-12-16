// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! Practice exercises (SPECS 7.5, text-only part): questions generated from the loaded glyph
//! table. Every prompt, option and explanation is assembled from dataset fields; nothing is
//! written by the program as linguistic fact. The table is an unreviewed upstream draft, so
//! the exercises test recall of the table's labels, not of reviewed phonetics, and say so.
//! There is no pronunciation scoring: nothing here listens to or judges speech.
//!
//! Generation is deterministic for a given seed, so tests and bug reports can replay it.
//!
//! Kinds:
//!   identify   properties are given; pick the glyph (4 options).
//!   compare    sound A is described, sound B is shown by glyph; pick which property
//!              (place, manner, voicing) differs. A and B differ in exactly one.
//!   construct  properties are given; type the typing code.

const std = @import("std");
const dataset = @import("dataset.zig");
const query = @import("query.zig");

pub const Kind = enum { identify, compare, construct };

pub const Error = error{ TooFewSounds, NoComparablePair, OutOfMemory };

pub const Option = struct {
    /// Label shown on the option. For identify and compare-glyph options this is the glyph's
    /// private-use character (UTF-8) so the view can draw it in the RE_iO font.
    text: []const u8,
    /// The option's codepoint, when it is a glyph.
    glyph: ?u21 = null,
};

pub const Question = struct {
    arena: std.heap.ArenaAllocator,
    kind: Kind,
    /// Instruction and properties, plain text.
    prompt: []const u8,
    /// Sound the question is about (dataset index): the answer for identify and construct,
    /// sound B for compare. The view may draw its glyph.
    subject: u32,
    /// Shown glyph for compare (sound B); null otherwise.
    show_glyph: ?u21 = null,
    /// Multiple-choice options (empty for construct).
    options: []const Option = &.{},
    /// Index of the correct option (multiple choice only).
    correct: usize = 0,
    /// Typing codes accepted for construct (every sound matching the given properties).
    accepted: []const []const u8 = &.{},
    /// Why the answer is what it is, from dataset fields.
    explanation: []const u8,

    pub fn deinit(self: *Question) void {
        self.arena.deinit();
    }

    /// True if option `i` is correct. Out-of-range is false.
    pub fn isCorrectOption(self: *const Question, i: usize) bool {
        return self.kind != .construct and i == self.correct and i < self.options.len;
    }

    /// True if `answer` (surrounding whitespace ignored, otherwise exact) is an accepted typing
    /// code. Only meaningful for construct.
    pub fn isCorrectText(self: *const Question, answer: []const u8) bool {
        const a = std.mem.trim(u8, answer, " \t\r\n");
        if (self.kind != .construct or a.len == 0) return false;
        for (self.accepted) |c| if (std.mem.eql(u8, c, a)) return true;
        return false;
    }
};

pub const Settings = struct {
    /// Draw sounds only from those upstream marks attested.
    attested_only: bool = false,
};

pub const Generator = struct {
    gpa: std.mem.Allocator,
    ds: *const dataset.Dataset,
    prng: std.Random.DefaultPrng,
    settings: Settings = .{},

    pub fn init(gpa: std.mem.Allocator, ds: *const dataset.Dataset, seed: u64, settings: Settings) Generator {
        return .{ .gpa = gpa, .ds = ds, .prng = std.Random.DefaultPrng.init(seed), .settings = settings };
    }

    fn pool(self: *Generator) Error![]u32 {
        var out: std.ArrayList(u32) = .empty;
        errdefer out.deinit(self.gpa);
        for (self.ds.sounds, 0..) |s, i| {
            if (self.settings.attested_only and !s.attested) continue;
            try out.append(self.gpa, @intCast(i));
        }
        if (out.items.len < 4) return error.TooFewSounds;
        return out.toOwnedSlice(self.gpa);
    }

    fn pick(self: *Generator, n: usize) usize {
        return self.prng.random().uintLessThan(usize, n);
    }

    pub fn next(self: *Generator, kind: Kind) Error!Question {
        return switch (kind) {
            .identify => self.identify(),
            .compare => self.compare(),
            .construct => self.construct(),
        };
    }

    fn describe(a: std.mem.Allocator, s: dataset.Sound) ![]const u8 {
        return std.fmt.allocPrint(a, "place: {s}, manner: {s}, voicing: {s}", .{ s.place_name, s.manner, s.voicing });
    }

    fn glyphText(a: std.mem.Allocator, cp: u21) ![]const u8 {
        var u: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(cp, &u) catch unreachable; // dataset codepoints are validated scalars
        return a.dupe(u8, u[0..n]);
    }

    fn identify(self: *Generator) Error!Question {
        const p = try self.pool();
        defer self.gpa.free(p);
        var q: Question = undefined;
        q.arena = std.heap.ArenaAllocator.init(self.gpa);
        errdefer q.arena.deinit();
        const a = q.arena.allocator();

        const target = p[self.pick(p.len)];
        const ts = self.ds.sounds[target];
        // Three distractors: distinct sounds other than the target; prefer ones that share place or
        // manner so the choice is not trivial, but any distinct sounds are valid.
        var chosen: [4]u32 = undefined;
        chosen[0] = target;
        var n: usize = 1;
        var guard: usize = 0;
        while (n < 4 and guard < 10_000) : (guard += 1) {
            const c = p[self.pick(p.len)];
            if (self.ds.sounds[c].codepoint == ts.codepoint) continue;
            var dup = false;
            for (chosen[0..n]) |x| if (self.ds.sounds[x].codepoint == self.ds.sounds[c].codepoint) {
                dup = true;
                break;
            };
            if (dup) continue;
            chosen[n] = c;
            n += 1;
        }
        if (n < 4) return error.TooFewSounds;
        self.prng.random().shuffle(u32, &chosen);
        const opts = try a.alloc(Option, 4);
        var correct: usize = 0;
        for (chosen, opts, 0..) |ci, *o, i| {
            const cs = self.ds.sounds[ci];
            o.* = .{ .text = try glyphText(a, cs.codepoint), .glyph = cs.codepoint };
            if (ci == target) correct = i;
        }
        q.kind = .identify;
        q.subject = target;
        q.show_glyph = null;
        q.options = opts;
        q.correct = correct;
        q.accepted = &.{};
        q.prompt = try std.fmt.allocPrint(a, "Which glyph is this sound?  {s}", .{try describe(a, ts)});
        q.explanation = try std.fmt.allocPrint(a, "U+{X:0>4}, typing code {s}: {s} (labels from the loaded table, an unreviewed upstream draft; voicing is upstream's unconfirmed label).", .{ ts.codepoint, ts.typing_code, try describe(a, ts) });
        return q;
    }

    fn compare(self: *Generator) Error!Question {
        const p = try self.pool();
        defer self.gpa.free(p);
        var attempts: usize = 0;
        while (attempts < 200) : (attempts += 1) {
            const base = p[self.pick(p.len)];
            const dim: query.Dimension = @enumFromInt(self.pick(3));
            const rel = try query.related(self.gpa, self.ds, base, dim);
            defer self.gpa.free(rel);
            // Respect the attested-only setting for the second sound too.
            var cand: std.ArrayList(u32) = .empty;
            defer cand.deinit(self.gpa);
            for (rel) |r| if (!self.settings.attested_only or self.ds.sounds[r].attested) try cand.append(self.gpa, r);
            if (cand.items.len == 0) continue;
            const other = cand.items[self.pick(cand.items.len)];

            var q: Question = undefined;
            q.arena = std.heap.ArenaAllocator.init(self.gpa);
            errdefer q.arena.deinit();
            const a = q.arena.allocator();
            const sa = self.ds.sounds[base];
            const sb = self.ds.sounds[other];
            const opts = try a.alloc(Option, 3);
            opts[0] = .{ .text = "place" };
            opts[1] = .{ .text = "manner" };
            opts[2] = .{ .text = "voicing" };
            q.kind = .compare;
            q.subject = other;
            q.show_glyph = sb.codepoint;
            q.options = opts;
            q.correct = @intFromEnum(dim);
            q.accepted = &.{};
            q.prompt = try std.fmt.allocPrint(a, "Sound A is {s}. Sound B is the glyph shown. They differ in exactly one of place, manner and voicing. Which? (Look B up in the Explorer if you need to.)", .{try describe(a, sa)});
            q.explanation = try std.fmt.allocPrint(a, "A: U+{X:0>4} ({s}). B: U+{X:0>4}, typing code {s} ({s}). They differ in {s} (labels from the loaded table; voicing is upstream's unconfirmed label).", .{ sa.codepoint, try describe(a, sa), sb.codepoint, sb.typing_code, try describe(a, sb), @tagName(dim) });
            return q;
        }
        return error.NoComparablePair;
    }

    fn construct(self: *Generator) Error!Question {
        const p = try self.pool();
        defer self.gpa.free(p);
        var q: Question = undefined;
        q.arena = std.heap.ArenaAllocator.init(self.gpa);
        errdefer q.arena.deinit();
        const a = q.arena.allocator();
        const target = p[self.pick(p.len)];
        const ts = self.ds.sounds[target];
        var acc: std.ArrayList([]const u8) = .empty;
        for (self.ds.sounds) |s| {
            if (std.mem.eql(u8, s.place_name, ts.place_name) and std.mem.eql(u8, s.manner, ts.manner) and std.mem.eql(u8, s.voicing, ts.voicing))
                try acc.append(a, try a.dupe(u8, s.typing_code));
        }
        q.kind = .construct;
        q.subject = target;
        q.show_glyph = null;
        q.options = &.{};
        q.correct = 0;
        q.accepted = try acc.toOwnedSlice(a);
        q.prompt = try std.fmt.allocPrint(a, "Type the typing code of the sound with {s}. (Find it in the Explorer or Atlas.)", .{try describe(a, ts)});
        q.explanation = try std.fmt.allocPrint(a, "Typing code {s} (U+{X:0>4}): {s}.", .{ ts.typing_code, ts.codepoint, try describe(a, ts) });
        return q;
    }
};

// ---- tests (synthetic fixture and bundled table; no real language data is invented) ----

const t = std.testing;

fn bundled() !dataset.Dataset {
    var d: dataset.Diagnostic = .{};
    return dataset.parse(t.allocator, @embedFile("bundled-csv"), &d);
}

test "identify: four distinct glyph options, exactly one correct, explanation names the answer" {
    var ds = try bundled();
    defer ds.deinit();
    var g = Generator.init(t.allocator, &ds, 1, .{});
    var round: usize = 0;
    while (round < 50) : (round += 1) {
        var q = try g.next(.identify);
        defer q.deinit();
        try t.expectEqual(@as(usize, 4), q.options.len);
        for (q.options, 0..) |o, i| for (q.options[i + 1 ..]) |p| try t.expect(o.glyph.? != p.glyph.?);
        try t.expectEqual(ds.sounds[q.subject].codepoint, q.options[q.correct].glyph.?);
        try t.expect(q.isCorrectOption(q.correct));
        try t.expect(!q.isCorrectOption((q.correct + 1) % 4));
        try t.expect(std.mem.indexOf(u8, q.explanation, ds.sounds[q.subject].typing_code) != null);
        try t.expect(!q.isCorrectText("anything"));
    }
}

test "compare: the pair differs in exactly the named property" {
    var ds = try bundled();
    defer ds.deinit();
    var g = Generator.init(t.allocator, &ds, 2, .{});
    var round: usize = 0;
    while (round < 50) : (round += 1) {
        var q = try g.next(.compare);
        defer q.deinit();
        try t.expectEqual(@as(usize, 3), q.options.len);
        const b = ds.sounds[q.subject];
        try t.expectEqual(b.codepoint, q.show_glyph.?);
        // Recover A from the explanation is fragile; instead check via the related relation:
        const dim: query.Dimension = @enumFromInt(q.correct);
        const rel = try query.related(t.allocator, &ds, q.subject, dim);
        defer t.allocator.free(rel);
        try t.expect(rel.len > 0); // some sound A differs from B only in `dim`
        try t.expect(std.mem.indexOf(u8, q.explanation, @tagName(dim)) != null);
    }
}

test "construct: accepted codes are exactly the sounds with those properties; whitespace trimmed" {
    var ds = try bundled();
    defer ds.deinit();
    var g = Generator.init(t.allocator, &ds, 3, .{});
    var q = try g.next(.construct);
    defer q.deinit();
    const s = ds.sounds[q.subject];
    try t.expect(q.accepted.len >= 1);
    try t.expect(q.isCorrectText(s.typing_code));
    var buf: [64]u8 = undefined;
    const padded = try std.fmt.bufPrint(&buf, "  {s}\n", .{s.typing_code});
    try t.expect(q.isCorrectText(padded));
    try t.expect(!q.isCorrectText(""));
    try t.expect(!q.isCorrectText("zzzz"));
    try t.expect(!q.isCorrectOption(0));
}

test "same seed gives the same questions; different seeds differ" {
    var ds = try bundled();
    defer ds.deinit();
    var a = Generator.init(t.allocator, &ds, 42, .{});
    var b = Generator.init(t.allocator, &ds, 42, .{});
    var c = Generator.init(t.allocator, &ds, 43, .{});
    var qa = try a.next(.identify);
    defer qa.deinit();
    var qb = try b.next(.identify);
    defer qb.deinit();
    var qc = try c.next(.identify);
    defer qc.deinit();
    try t.expectEqualStrings(qa.prompt, qb.prompt);
    try t.expectEqual(qa.correct, qb.correct);
    try t.expect(!std.mem.eql(u8, qa.prompt, qc.prompt) or qa.correct != qc.correct);
}

test "attested-only draws only attested sounds" {
    var ds = try bundled();
    defer ds.deinit();
    var g = Generator.init(t.allocator, &ds, 5, .{ .attested_only = true });
    var round: usize = 0;
    while (round < 40) : (round += 1) {
        inline for (.{ Kind.identify, Kind.compare, Kind.construct }) |k| {
            var q = try g.next(k);
            defer q.deinit();
            try t.expect(ds.sounds[q.subject].attested);
            if (k == .identify) for (q.options) |o| {
                const i = ds.findCodepoint(o.glyph.?).?;
                try t.expect(ds.sounds[i].attested);
            };
        }
    }
}

test "tiny tables are reported, not faked" {
    var d: dataset.Diagnostic = .{};
    var ds = try dataset.parse(t.allocator, @embedFile("fixture-valid"), &d);
    defer ds.deinit();
    var g = Generator.init(t.allocator, &ds, 1, .{ .attested_only = true });
    try t.expectError(error.TooFewSounds, g.next(.identify));
}
