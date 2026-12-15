// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! Dictionary model (SPECS 7.4): local entries with headword, language, several pronunciations,
//! gloss, notes and source, stored as a versioned UTF-8 JSON file.
//!
//! Entries are user data. Nothing here supplies linguistic content, and nothing is "reviewed"
//! automatically: an entry is either `user` (created in this program) or `imported` (read from
//! a file). Imported entries are never edited in place by the UI; copy one to change it.
//!
//! Import is two steps. `planImport` compares incoming entries with the dictionary and returns
//! a preview; `applyImport` then acts on it. A duplicate (same headword and language) is never
//! overwritten unless the caller asks for `.replace` explicitly, and only user-confirmed.
//!
//! Ownership: a `Dictionary` owns all its strings (allocated with the allocator given to `init`).

const std = @import("std");

pub const max_file_bytes = 16 * 1024 * 1024;
pub const max_entries = 100_000;
pub const max_short_bytes = 1024; // headword, language, one pronunciation
pub const max_long_bytes = 64 * 1024; // gloss, notes, source
pub const max_pronunciations = 32;

pub const format_name = "reio-studio-dictionary";
pub const format_version: u32 = 1;

pub const Origin = enum { user, imported };
pub const System = enum { ipa, reio, other };

pub const Pronunciation = struct { system: System = .ipa, text: []const u8 = "" };

/// Borrowed view used to create or update an entry; the dictionary copies the strings.
pub const EntryInput = struct {
    headword: []const u8,
    language: []const u8,
    pronunciations: []const Pronunciation = &.{},
    gloss: []const u8 = "",
    notes: []const u8 = "",
    source: []const u8 = "",
};

pub const ValidationError = error{
    EmptyHeadword,
    EmptyLanguage,
    FieldTooLong,
    TooManyPronunciations,
    EmptyPronunciation,
    ControlCharacter,
    InvalidUtf8,
};

pub const Error = ValidationError || error{ OutOfBounds, TooManyEntries, OutOfMemory };

fn hasBadControl(s: []const u8) bool {
    for (s) |c| if (c == 0) return true;
    return false;
}

/// Checks one entry's fields. Does not touch the dictionary.
pub fn validate(in: EntryInput) ValidationError!void {
    if (in.headword.len == 0) return error.EmptyHeadword;
    if (in.language.len == 0) return error.EmptyLanguage;
    if (in.headword.len > max_short_bytes or in.language.len > max_short_bytes) return error.FieldTooLong;
    if (in.gloss.len > max_long_bytes or in.notes.len > max_long_bytes or in.source.len > max_long_bytes) return error.FieldTooLong;
    if (in.pronunciations.len > max_pronunciations) return error.TooManyPronunciations;
    const strs = [_][]const u8{ in.headword, in.language, in.gloss, in.notes, in.source };
    for (strs) |s| {
        if (!std.unicode.utf8ValidateSlice(s)) return error.InvalidUtf8;
        if (hasBadControl(s)) return error.ControlCharacter;
    }
    for (in.pronunciations) |p| {
        if (p.text.len == 0) return error.EmptyPronunciation;
        if (p.text.len > max_short_bytes) return error.FieldTooLong;
        if (!std.unicode.utf8ValidateSlice(p.text)) return error.InvalidUtf8;
        if (hasBadControl(p.text)) return error.ControlCharacter;
    }
}

pub const Entry = struct {
    origin: Origin,
    headword: []u8,
    language: []u8,
    pronunciations: []Pronunciation,
    gloss: []u8,
    notes: []u8,
    source: []u8,

    fn make(gpa: std.mem.Allocator, in: EntryInput, origin: Origin) std.mem.Allocator.Error!Entry {
        var e: Entry = .{ .origin = origin, .headword = &.{}, .language = &.{}, .pronunciations = &.{}, .gloss = &.{}, .notes = &.{}, .source = &.{} };
        errdefer e.free(gpa);
        e.headword = try dupe(gpa, in.headword);
        e.language = try dupe(gpa, in.language);
        e.gloss = try dupe(gpa, in.gloss);
        e.notes = try dupe(gpa, in.notes);
        e.source = try dupe(gpa, in.source);
        if (in.pronunciations.len > 0) {
            const ps = try gpa.alloc(Pronunciation, in.pronunciations.len);
            for (ps) |*p| p.* = .{ .text = &.{} };
            e.pronunciations = ps;
            for (in.pronunciations, ps) |src, *dst| dst.* = .{ .system = src.system, .text = try dupe(gpa, src.text) };
        }
        return e;
    }

    fn dupe(gpa: std.mem.Allocator, s: []const u8) std.mem.Allocator.Error![]u8 {
        return if (s.len == 0) &.{} else try gpa.dupe(u8, s);
    }

    fn free(self: Entry, gpa: std.mem.Allocator) void {
        for ([_][]u8{ self.headword, self.language, self.gloss, self.notes, self.source }) |s| if (s.len > 0) gpa.free(s);
        for (self.pronunciations) |p| if (p.text.len > 0) gpa.free(@constCast(p.text));
        if (self.pronunciations.len > 0) gpa.free(self.pronunciations);
    }

    pub fn input(self: *const Entry) EntryInput {
        return .{ .headword = self.headword, .language = self.language, .pronunciations = self.pronunciations, .gloss = self.gloss, .notes = self.notes, .source = self.source };
    }
};

/// Same headword and language (exact, byte for byte: no case or Unicode folding).
fn sameKey(a: EntryInput, b: EntryInput) bool {
    return std.mem.eql(u8, a.headword, b.headword) and std.mem.eql(u8, a.language, b.language);
}

fn sameContent(a: EntryInput, b: EntryInput) bool {
    if (!sameKey(a, b)) return false;
    if (!std.mem.eql(u8, a.gloss, b.gloss) or !std.mem.eql(u8, a.notes, b.notes) or !std.mem.eql(u8, a.source, b.source)) return false;
    if (a.pronunciations.len != b.pronunciations.len) return false;
    for (a.pronunciations, b.pronunciations) |x, y| {
        if (x.system != y.system or !std.mem.eql(u8, x.text, y.text)) return false;
    }
    return true;
}

pub const Dictionary = struct {
    gpa: std.mem.Allocator,
    entries: std.ArrayList(Entry),
    /// True when there are changes not yet saved.
    dirty: bool = false,

    pub fn init(gpa: std.mem.Allocator) Dictionary {
        return .{ .gpa = gpa, .entries = .empty };
    }

    pub fn deinit(self: *Dictionary) void {
        for (self.entries.items) |e| e.free(self.gpa);
        self.entries.deinit(self.gpa);
    }

    /// Index of the entry with the same headword and language, if any.
    pub fn findKey(self: *const Dictionary, headword: []const u8, language: []const u8) ?usize {
        for (self.entries.items, 0..) |e, i| {
            if (std.mem.eql(u8, e.headword, headword) and std.mem.eql(u8, e.language, language)) return i;
        }
        return null;
    }

    /// Adds a user entry. A duplicate key is refused with `error.Duplicate`, never merged.
    pub fn add(self: *Dictionary, in: EntryInput) (Error || error{Duplicate})!usize {
        try validate(in);
        if (self.entries.items.len >= max_entries) return error.TooManyEntries;
        if (self.findKey(in.headword, in.language) != null) return error.Duplicate;
        const e = try Entry.make(self.gpa, in, .user);
        errdefer e.free(self.gpa);
        try self.entries.append(self.gpa, e);
        self.dirty = true;
        return self.entries.items.len - 1;
    }

    /// Replaces the fields of a user entry. Imported entries are read-only (`error.ReadOnly`).
    /// Changing the key onto another existing entry is refused with `error.Duplicate`.
    pub fn update(self: *Dictionary, index: usize, in: EntryInput) (Error || error{ Duplicate, ReadOnly })!void {
        if (index >= self.entries.items.len) return error.OutOfBounds;
        if (self.entries.items[index].origin != .user) return error.ReadOnly;
        try validate(in);
        if (self.findKey(in.headword, in.language)) |other| if (other != index) return error.Duplicate;
        const e = try Entry.make(self.gpa, in, .user);
        self.entries.items[index].free(self.gpa);
        self.entries.items[index] = e;
        self.dirty = true;
    }

    /// Removes a user entry. Imported entries cannot be removed one by one (`error.ReadOnly`).
    pub fn remove(self: *Dictionary, index: usize) error{ OutOfBounds, ReadOnly }!void {
        if (index >= self.entries.items.len) return error.OutOfBounds;
        if (self.entries.items[index].origin != .user) return error.ReadOnly;
        self.entries.orderedRemove(index).free(self.gpa);
        self.dirty = true;
    }

    /// Copies any entry (usually an imported one) as a new user entry so it can be edited.
    /// The copy keeps the key, so it conflicts with the original: the caller must change the
    /// headword or language, or the language is suffixed by the caller. Returns the copy's
    /// input for the editor; nothing is added.
    pub fn copyForEdit(self: *const Dictionary, index: usize) error{OutOfBounds}!EntryInput {
        if (index >= self.entries.items.len) return error.OutOfBounds;
        return self.entries.items[index].input();
    }

    /// Indexes of entries matching `query`, in dictionary order. The query is split on spaces and
    /// every word must occur (ASCII case-insensitive) in the headword, language, a pronunciation,
    /// the gloss, notes or source. Non-ASCII text is matched byte for byte. An empty query
    /// matches everything. Caller frees.
    pub fn search(self: *const Dictionary, gpa: std.mem.Allocator, query: []const u8) std.mem.Allocator.Error![]usize {
        var out: std.ArrayList(usize) = .empty;
        errdefer out.deinit(gpa);
        for (self.entries.items, 0..) |e, i| {
            var ok = true;
            var words = std.mem.tokenizeScalar(u8, query, ' ');
            while (words.next()) |w| {
                if (!entryHas(e, w)) {
                    ok = false;
                    break;
                }
            }
            if (ok) try out.append(gpa, i);
        }
        return out.toOwnedSlice(gpa);
    }
};

/// True if `needle` occurs in `hay`, ASCII case-insensitive (other bytes compare exactly).
fn containsFold(hay: []const u8, needle: []const u8) bool {
    if (needle.len == 0) return true;
    if (needle.len > hay.len) return false;
    var i: usize = 0;
    while (i + needle.len <= hay.len) : (i += 1) {
        if (std.ascii.eqlIgnoreCase(hay[i..][0..needle.len], needle)) return true;
    }
    return false;
}

fn entryHas(e: Entry, w: []const u8) bool {
    if (containsFold(e.headword, w)) return true;
    if (containsFold(e.language, w)) return true;
    if (containsFold(e.gloss, w)) return true;
    if (containsFold(e.notes, w)) return true;
    if (containsFold(e.source, w)) return true;
    for (e.pronunciations) |p| if (containsFold(p.text, w)) return true;
    return false;
}

// ---- file format (JSON, version 1) ----

const JsonPron = struct { system: []const u8 = "ipa", text: []const u8 = "" };
const JsonEntry = struct {
    origin: []const u8 = "user",
    headword: []const u8 = "",
    language: []const u8 = "",
    pronunciations: []const JsonPron = &.{},
    gloss: []const u8 = "",
    notes: []const u8 = "",
    source: []const u8 = "",
};
const JsonFile = struct {
    format: []const u8,
    version: u32,
    entries: []const JsonEntry = &.{},
};

/// Serializes in dictionary order with fixed key order. Caller frees.
pub fn toJson(gpa: std.mem.Allocator, d: *const Dictionary) std.mem.Allocator.Error![]u8 {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const es = try a.alloc(JsonEntry, d.entries.items.len);
    for (d.entries.items, es) |e, *o| {
        const ps = try a.alloc(JsonPron, e.pronunciations.len);
        for (e.pronunciations, ps) |p, *q| q.* = .{ .system = @tagName(p.system), .text = p.text };
        o.* = .{ .origin = @tagName(e.origin), .headword = e.headword, .language = e.language, .pronunciations = ps, .gloss = e.gloss, .notes = e.notes, .source = e.source };
    }
    const file: JsonFile = .{ .format = format_name, .version = format_version, .entries = es };
    return std.json.Stringify.valueAlloc(gpa, file, .{ .whitespace = .indent_2 });
}

pub const LoadError = error{ TooLarge, InvalidJson, WrongFormat, UnsupportedVersion, InvalidUtf8, TooManyEntries, UnknownValue, OutOfMemory } || ValidationError;

/// One problem found while loading, with the 1-based entry number.
pub const Diagnostic = struct { entry: usize = 0 };

/// Parses and validates a whole file. All or nothing: the first invalid entry rejects the file
/// and `diag.entry` says which. Origins from the file are kept. Duplicate keys inside one file
/// are kept (the file is the user's data); `planImport` reports them.
pub fn fromJson(gpa: std.mem.Allocator, bytes: []const u8, diag: *Diagnostic) LoadError!Dictionary {
    diag.* = .{};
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
    if (f.entries.len > max_entries) return error.TooManyEntries;

    var d = Dictionary.init(gpa);
    errdefer d.deinit();
    try d.entries.ensureTotalCapacity(gpa, f.entries.len);
    var prons: std.ArrayList(Pronunciation) = .empty;
    defer prons.deinit(gpa);
    for (f.entries, 1..) |je, n| {
        diag.entry = n;
        const origin = std.meta.stringToEnum(Origin, je.origin) orelse return error.UnknownValue;
        prons.clearRetainingCapacity();
        for (je.pronunciations) |jp| {
            const sys = std.meta.stringToEnum(System, jp.system) orelse return error.UnknownValue;
            try prons.append(gpa, .{ .system = sys, .text = jp.text });
        }
        const in: EntryInput = .{ .headword = je.headword, .language = je.language, .pronunciations = prons.items, .gloss = je.gloss, .notes = je.notes, .source = je.source };
        try validate(in);
        d.entries.appendAssumeCapacity(try Entry.make(gpa, in, origin));
    }
    diag.entry = 0;
    return d;
}

// ---- import with preview ----

pub const Action = enum {
    /// No entry with this key exists: will be added.
    new,
    /// An entry with this key exists and has identical content: nothing to do.
    identical,
    /// An entry with this key exists with different content: needs a decision.
    conflict,
    /// The same key appears earlier in the incoming file: later one is skipped.
    repeated_in_file,
};

pub const PlanItem = struct {
    action: Action,
    /// Index into the incoming dictionary.
    incoming: usize,
    /// Index of the existing entry for `identical` and `conflict`.
    existing: ?usize = null,
};

pub const Policy = enum {
    /// Add only `new` items; leave every existing entry as it is. The default.
    skip_existing,
    /// Add `new` items and also add conflicts as separate entries, with `(imported)` appended
    /// to the language tag so keys stay unique.
    keep_both,
    /// Add `new` items and replace existing entries in conflicts. Never use without the user
    /// choosing it after seeing the preview. Existing entries in a conflict are replaced
    /// whatever their origin.
    replace,
};

/// Compares every incoming entry with `d` and with earlier incoming entries. Changes nothing.
/// Caller frees the result.
pub fn planImport(gpa: std.mem.Allocator, d: *const Dictionary, incoming: *const Dictionary) std.mem.Allocator.Error![]PlanItem {
    const out = try gpa.alloc(PlanItem, incoming.entries.items.len);
    errdefer gpa.free(out);
    for (incoming.entries.items, 0..) |e, i| {
        const in = e.input();
        var item: PlanItem = .{ .action = .new, .incoming = i };
        var j: usize = 0;
        while (j < i) : (j += 1) {
            if (sameKey(in, incoming.entries.items[j].input())) {
                item.action = .repeated_in_file;
                break;
            }
        }
        if (item.action == .new) if (d.findKey(e.headword, e.language)) |k| {
            item.existing = k;
            item.action = if (sameContent(in, d.entries.items[k].input())) .identical else .conflict;
        };
        out[i] = item;
    }
    return out;
}

pub const ImportResult = struct { added: usize = 0, replaced: usize = 0, skipped: usize = 0 };

/// Applies a plan from `planImport` (made against the same, unchanged `d`). Imported entries
/// get origin `imported`. If it fails with `OutOfMemory` or `TooManyEntries` part way, entries
/// already added remain; nothing is half-written on disk because saving is separate.
pub fn applyImport(d: *Dictionary, incoming: *const Dictionary, plan: []const PlanItem, policy: Policy) (error{ TooManyEntries, OutOfMemory })!ImportResult {
    var res: ImportResult = .{};
    for (plan) |item| {
        const e = incoming.entries.items[item.incoming];
        switch (item.action) {
            .identical, .repeated_in_file => res.skipped += 1,
            .new => {
                try addImported(d, e.input());
                res.added += 1;
            },
            .conflict => switch (policy) {
                .skip_existing => res.skipped += 1,
                .keep_both => {
                    var buf: [max_short_bytes + 16]u8 = undefined;
                    const tag = std.fmt.bufPrint(&buf, "{s} (imported)", .{e.language}) catch {
                        res.skipped += 1;
                        continue;
                    };
                    var in = e.input();
                    in.language = tag;
                    if (d.findKey(in.headword, in.language) != null or tag.len > max_short_bytes) {
                        res.skipped += 1;
                        continue;
                    }
                    try addImported(d, in);
                    res.added += 1;
                },
                .replace => {
                    const k = item.existing.?;
                    const ne = try Entry.make(d.gpa, e.input(), .imported);
                    d.entries.items[k].free(d.gpa);
                    d.entries.items[k] = ne;
                    d.dirty = true;
                    res.replaced += 1;
                },
            },
        }
    }
    return res;
}

fn addImported(d: *Dictionary, in: EntryInput) (error{ TooManyEntries, OutOfMemory })!void {
    if (d.entries.items.len >= max_entries) return error.TooManyEntries;
    const ne = try Entry.make(d.gpa, in, .imported);
    errdefer ne.free(d.gpa);
    try d.entries.append(d.gpa, ne);
    d.dirty = true;
}

// ---- tests (synthetic data only: these are not real RE_iO or language entries) ----

const t_ = std.testing;

fn sample(h: []const u8, lang: []const u8) EntryInput {
    return .{ .headword = h, .language = lang, .gloss = "synthetic gloss" };
}

test "add, duplicate refusal, update, remove" {
    var d = Dictionary.init(t_.allocator);
    defer d.deinit();
    const a = try d.add(.{ .headword = "alpha", .language = "test", .pronunciations = &.{ .{ .system = .ipa, .text = "x1" }, .{ .system = .reio, .text = "\u{F0000}" } }, .notes = "n" });
    try t_.expectEqual(@as(usize, 0), a);
    try t_.expectEqual(@as(usize, 2), d.entries.items[0].pronunciations.len);
    try t_.expectError(error.Duplicate, d.add(sample("alpha", "test")));
    _ = try d.add(sample("alpha", "other")); // same headword, different language is a different entry
    try t_.expectError(error.Duplicate, d.update(1, sample("alpha", "test")));
    try d.update(1, .{ .headword = "beta", .language = "other", .gloss = "g2" });
    try t_.expectEqualStrings("beta", d.entries.items[1].headword);
    try d.remove(0);
    try t_.expectEqual(@as(usize, 1), d.entries.items.len);
    try t_.expectError(error.OutOfBounds, d.remove(5));
}

test "validation" {
    var d = Dictionary.init(t_.allocator);
    defer d.deinit();
    try t_.expectError(error.EmptyHeadword, d.add(.{ .headword = "", .language = "t" }));
    try t_.expectError(error.EmptyLanguage, d.add(.{ .headword = "h", .language = "" }));
    try t_.expectError(error.ControlCharacter, d.add(.{ .headword = "a\x00b", .language = "t" }));
    try t_.expectError(error.EmptyPronunciation, d.add(.{ .headword = "h", .language = "t", .pronunciations = &.{.{ .text = "" }} }));
    const long: [max_short_bytes + 1]u8 = @splat('x');
    try t_.expectError(error.FieldTooLong, d.add(.{ .headword = &long, .language = "t" }));
    try t_.expectError(error.InvalidUtf8, d.add(.{ .headword = "\xff", .language = "t" }));
    try t_.expectEqual(@as(usize, 0), d.entries.items.len);
    try t_.expect(!d.dirty);
}

test "search is ASCII case-insensitive and ANDs words" {
    var d = Dictionary.init(t_.allocator);
    defer d.deinit();
    _ = try d.add(.{ .headword = "Alpha", .language = "test", .gloss = "first letter" });
    _ = try d.add(.{ .headword = "beta", .language = "test", .gloss = "second letter", .pronunciations = &.{.{ .text = "bɛtə" }} });
    const all = try d.search(t_.allocator, "");
    defer t_.allocator.free(all);
    try t_.expectEqual(@as(usize, 2), all.len);
    const r = try d.search(t_.allocator, "ALPHA letter");
    defer t_.allocator.free(r);
    try t_.expectEqualSlices(usize, &.{0}, r);
    const p = try d.search(t_.allocator, "bɛtə");
    defer t_.allocator.free(p);
    try t_.expectEqualSlices(usize, &.{1}, p);
    const none = try d.search(t_.allocator, "alpha second");
    defer t_.allocator.free(none);
    try t_.expectEqual(@as(usize, 0), none.len);
}

test "json round trip keeps origin, order and exact text" {
    var d = Dictionary.init(t_.allocator);
    defer d.deinit();
    _ = try d.add(.{ .headword = "e\u{0301}", .language = "t", .pronunciations = &.{.{ .system = .other, .text = "q" }}, .notes = "a\nb \"q\"" });
    var inc = Dictionary.init(t_.allocator);
    defer inc.deinit();
    _ = try inc.add(sample("zed", "t"));
    const plan = try planImport(t_.allocator, &d, &inc);
    defer t_.allocator.free(plan);
    _ = try applyImport(&d, &inc, plan, .skip_existing);
    const json = try toJson(t_.allocator, &d);
    defer t_.allocator.free(json);
    var diag: Diagnostic = .{};
    var l = try fromJson(t_.allocator, json, &diag);
    defer l.deinit();
    try t_.expectEqual(@as(usize, 2), l.entries.items.len);
    try t_.expectEqualStrings("e\u{0301}", l.entries.items[0].headword);
    try t_.expectEqual(Origin.user, l.entries.items[0].origin);
    try t_.expectEqual(Origin.imported, l.entries.items[1].origin);
    try t_.expectEqual(System.other, l.entries.items[0].pronunciations[0].system);
    try t_.expectEqualStrings("a\nb \"q\"", l.entries.items[0].notes);
    try t_.expect(!l.dirty);
}

test "load rejects bad files and names the entry" {
    var diag: Diagnostic = .{};
    try t_.expectError(error.InvalidJson, fromJson(t_.allocator, "not json", &diag));
    try t_.expectError(error.WrongFormat, fromJson(t_.allocator, "{\"format\":\"x\",\"version\":1}", &diag));
    try t_.expectError(error.UnsupportedVersion, fromJson(t_.allocator, "{\"format\":\"reio-studio-dictionary\",\"version\":2}", &diag));
    try t_.expectError(error.InvalidUtf8, fromJson(t_.allocator, "\xff", &diag));
    const bad = "{\"format\":\"reio-studio-dictionary\",\"version\":1,\"entries\":[{\"headword\":\"a\",\"language\":\"t\"},{\"headword\":\"\",\"language\":\"t\"}]}";
    try t_.expectError(error.EmptyHeadword, fromJson(t_.allocator, bad, &diag));
    try t_.expectEqual(@as(usize, 2), diag.entry);
    const badorigin = "{\"format\":\"reio-studio-dictionary\",\"version\":1,\"entries\":[{\"headword\":\"a\",\"language\":\"t\",\"origin\":\"reviewed\"}]}";
    try t_.expectError(error.UnknownValue, fromJson(t_.allocator, badorigin, &diag));
}

test "import preview classifies and never overwrites by default" {
    var d = Dictionary.init(t_.allocator);
    defer d.deinit();
    _ = try d.add(.{ .headword = "same", .language = "t", .gloss = "g" });
    _ = try d.add(.{ .headword = "diff", .language = "t", .gloss = "mine" });
    var inc = Dictionary.init(t_.allocator);
    defer inc.deinit();
    _ = try inc.add(.{ .headword = "same", .language = "t", .gloss = "g" });
    _ = try inc.add(.{ .headword = "diff", .language = "t", .gloss = "theirs" });
    _ = try inc.add(sample("fresh", "t"));
    const plan = try planImport(t_.allocator, &d, &inc);
    defer t_.allocator.free(plan);
    try t_.expectEqual(Action.identical, plan[0].action);
    try t_.expectEqual(Action.conflict, plan[1].action);
    try t_.expectEqual(@as(?usize, 1), plan[1].existing);
    try t_.expectEqual(Action.new, plan[2].action);

    const r = try applyImport(&d, &inc, plan, .skip_existing);
    try t_.expectEqual(@as(usize, 1), r.added);
    try t_.expectEqual(@as(usize, 2), r.skipped);
    try t_.expectEqualStrings("mine", d.entries.items[1].gloss);
    try t_.expectEqual(Origin.imported, d.entries.items[2].origin);
}

test "keep_both and replace are explicit; repeats inside a file are reported" {
    var d = Dictionary.init(t_.allocator);
    defer d.deinit();
    _ = try d.add(.{ .headword = "diff", .language = "t", .gloss = "mine" });
    const json = "{\"format\":\"reio-studio-dictionary\",\"version\":1,\"entries\":[" ++
        "{\"headword\":\"diff\",\"language\":\"t\",\"gloss\":\"theirs\"}," ++
        "{\"headword\":\"diff\",\"language\":\"t\",\"gloss\":\"again\"}]}";
    var diag: Diagnostic = .{};
    var inc = try fromJson(t_.allocator, json, &diag);
    defer inc.deinit();
    const plan = try planImport(t_.allocator, &d, &inc);
    defer t_.allocator.free(plan);
    try t_.expectEqual(Action.conflict, plan[0].action);
    try t_.expectEqual(Action.repeated_in_file, plan[1].action);

    const r1 = try applyImport(&d, &inc, plan, .keep_both);
    try t_.expectEqual(@as(usize, 1), r1.added);
    try t_.expectEqualStrings("t (imported)", d.entries.items[1].language);
    try t_.expectEqualStrings("mine", d.entries.items[0].gloss);

    const r2 = try applyImport(&d, &inc, plan, .replace);
    try t_.expectEqual(@as(usize, 1), r2.replaced);
    try t_.expectEqualStrings("theirs", d.entries.items[0].gloss);
    try t_.expectEqual(Origin.imported, d.entries.items[0].origin);
    try t_.expectError(error.ReadOnly, d.update(0, sample("diff", "t")));
    try t_.expectError(error.ReadOnly, d.remove(0));
}

test "no leaks on failed add" {
    var failing = t_.FailingAllocator.init(t_.allocator, .{ .fail_index = 3 });
    var d = Dictionary.init(failing.allocator());
    defer d.deinit();
    try t_.expectError(error.OutOfMemory, d.add(.{ .headword = "a", .language = "t", .pronunciations = &.{.{ .text = "p" }}, .gloss = "g", .notes = "n", .source = "s" }));
    try t_.expectEqual(@as(usize, 0), d.entries.items.len);
}

test "documentation example parses (docs/manpages/reio-dictionary.5.md)" {
    var diag: Diagnostic = .{};
    var d = try fromJson(t_.allocator, @embedFile("doc-dictionary-example"), &diag);
    defer d.deinit();
    try t_.expectEqual(@as(usize, 1), d.entries.items.len);
    try t_.expectEqual(@as(usize, 2), d.entries.items[0].pronunciations.len);
    try t_.expectEqual(Origin.user, d.entries.items[0].origin);
}
