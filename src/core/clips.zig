// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! The clip library: a list of audio files with their provenance.
//!
//! Two kinds of entry share one manifest format (`docs/manpages/reio-clips.5.md`):
//!
//!   reference   a recording made by someone else. It MUST carry author, source URL, licence
//!               and the SHA-256 of the file, so that nothing without a stated licence can be
//!               listed. The program ships none.
//!   recording   the user's own recording, made in the program. Carries when it was made.
//!
//! A clip may name a sound (`U+XXXX` of the loaded table). That link is the clip owner's claim,
//! not a verified fact, and is reported as such: `sound_review` is `unreviewed` unless a person
//! marked it `reviewed`. The program never infers a link from names or IPA labels.
//!
//! No I/O here: callers pass bytes in and get bytes out.

const std = @import("std");

pub const format_name = "reio-clips";
pub const format_version: u32 = 1;
pub const max_file_bytes = 8 * 1024 * 1024;
pub const max_clips = 20_000;
pub const max_short = 512;
pub const max_long = 16 * 1024;

pub const Kind = enum { reference, recording };
pub const SoundReview = enum { unreviewed, reviewed };

pub const Error = error{
    EmptyId,
    BadId,
    DuplicateId,
    BadFile,
    BadSound,
    MissingAuthor,
    MissingSource,
    BadSourceUrl,
    MissingLicence,
    BadChecksum,
    MissingCreated,
    FieldTooLong,
    TooManyClips,
    NotFound,
    OutOfMemory,
};

pub const LoadError = Error || error{ TooLarge, InvalidUtf8, InvalidJson, WrongFormat, UnsupportedVersion, UnknownValue };

/// Plain input, borrowed. Used to add a clip and as the parsed form.
pub const Input = struct {
    id: []const u8,
    kind: Kind,
    /// Path inside the library directory, `/` separators, no `..`, ends in `.wav`.
    file: []const u8,
    title: []const u8 = "",
    /// `U+XXXX` of a sound in the loaded table, or empty.
    sound: []const u8 = "",
    sound_review: SoundReview = .unreviewed,
    /// The label the source gave the clip (for example an IPA name). Shown as the source's words.
    source_label: []const u8 = "",
    author: []const u8 = "",
    source_url: []const u8 = "",
    /// SPDX identifier where one exists, otherwise the licence's name.
    licence: []const u8 = "",
    licence_url: []const u8 = "",
    /// Lower-case hex SHA-256 of the file.
    sha256: []const u8 = "",
    /// ISO 8601 UTC time for recordings, for example `2026-12-15T19:30:00Z`.
    created: []const u8 = "",
    notes: []const u8 = "",
};

pub fn validate(in: Input) Error!void {
    if (in.id.len == 0) return error.EmptyId;
    if (in.id.len > 64) return error.BadId;
    for (in.id) |c| switch (c) {
        'a'...'z', '0'...'9', '.', '_', '-' => {},
        else => return error.BadId,
    };
    if (in.id[0] == '.') return error.BadId;
    if (!safeRelative(in.file) or !std.mem.endsWith(u8, in.file, ".wav")) return error.BadFile;
    for ([_][]const u8{ in.title, in.source_label, in.author, in.source_url, in.licence, in.licence_url, in.created }) |s| {
        if (s.len > max_short) return error.FieldTooLong;
    }
    if (in.notes.len > max_long) return error.FieldTooLong;
    if (in.sound.len != 0 and !validSound(in.sound)) return error.BadSound;
    switch (in.kind) {
        .reference => {
            if (std.mem.trim(u8, in.author, " \t").len == 0) return error.MissingAuthor;
            if (in.source_url.len == 0) return error.MissingSource;
            if (!std.mem.startsWith(u8, in.source_url, "https://") and !std.mem.startsWith(u8, in.source_url, "http://")) return error.BadSourceUrl;
            if (std.mem.trim(u8, in.licence, " \t").len == 0) return error.MissingLicence;
            if (!validHash(in.sha256)) return error.BadChecksum;
        },
        .recording => {
            if (in.created.len == 0) return error.MissingCreated;
            if (in.sha256.len != 0 and !validHash(in.sha256)) return error.BadChecksum;
        },
    }
}

/// A relative path that stays inside the library: no leading `/`, no drive letter, no
/// backslash, no empty or `.`/`..` component, no control characters.
pub fn safeRelative(p: []const u8) bool {
    if (p.len == 0 or p.len > 256) return false;
    if (p[0] == '/' or p[0] == '\\') return false;
    if (p.len >= 2 and p[1] == ':') return false;
    for (p) |c| if (c == '\\' or c < 0x20 or c == 0x7f) return false;
    var it = std.mem.splitScalar(u8, p, '/');
    while (it.next()) |part| {
        if (part.len == 0 or std.mem.eql(u8, part, ".") or std.mem.eql(u8, part, "..")) return false;
    }
    return true;
}

fn validSound(s: []const u8) bool {
    if (s.len < 6 or s.len > 8 or !std.mem.startsWith(u8, s, "U+")) return false;
    const cp = std.fmt.parseInt(u21, s[2..], 16) catch return false;
    for (s[2..]) |c| if (!std.ascii.isHex(c) or std.ascii.isLower(c)) return false;
    return cp <= 0x10FFFF;
}

fn validHash(h: []const u8) bool {
    if (h.len != 64) return false;
    for (h) |c| switch (c) {
        '0'...'9', 'a'...'f' => {},
        else => return false,
    };
    return true;
}

/// Lower-case hex SHA-256 of `bytes`.
pub fn sha256Hex(bytes: []const u8) [64]u8 {
    var d: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &d, .{});
    return std.fmt.bytesToHex(d, .lower);
}

/// True when `bytes` hash to the clip's recorded checksum. A clip without a checksum
/// (a recording) cannot be checked and is reported as not matching.
pub fn matchesChecksum(c: Clip, bytes: []const u8) bool {
    if (c.sha256.len == 0) return false;
    const h = sha256Hex(bytes);
    return std.mem.eql(u8, &h, c.sha256);
}

pub const Clip = Input; // strings owned by the Library's arena

pub const Library = struct {
    arena: std.heap.ArenaAllocator,
    gpa: std.mem.Allocator,
    clips: std.ArrayList(Clip) = .empty,

    pub fn init(gpa: std.mem.Allocator) Library {
        return .{ .arena = .init(gpa), .gpa = gpa };
    }

    pub fn deinit(self: *Library) void {
        self.clips.deinit(self.gpa);
        self.arena.deinit();
        self.* = undefined;
    }

    pub fn find(self: *const Library, id: []const u8) ?usize {
        for (self.clips.items, 0..) |c, i| if (std.mem.eql(u8, c.id, id)) return i;
        return null;
    }

    pub fn add(self: *Library, in: Input) Error!void {
        try validate(in);
        if (self.find(in.id) != null) return error.DuplicateId;
        if (self.clips.items.len >= max_clips) return error.TooManyClips;
        const a = self.arena.allocator();
        var c = in;
        inline for (.{ "id", "file", "title", "sound", "source_label", "author", "source_url", "licence", "licence_url", "sha256", "created", "notes" }) |f| {
            @field(c, f) = try a.dupe(u8, @field(in, f));
        }
        try self.clips.append(self.gpa, c);
    }

    pub fn remove(self: *Library, id: []const u8) Error!void {
        const i = self.find(id) orelse return error.NotFound;
        _ = self.clips.orderedRemove(i); // strings stay in the arena until deinit; bounded by max_clips adds per load
    }

    /// Clips linked to `sound` (`U+XXXX`), in manifest order.
    pub fn forSound(self: *const Library, gpa: std.mem.Allocator, sound: []const u8) Error![]usize {
        var out: std.ArrayList(usize) = .empty;
        errdefer out.deinit(gpa);
        for (self.clips.items, 0..) |c, i| if (c.sound.len != 0 and std.mem.eql(u8, c.sound, sound)) try out.append(gpa, i);
        return out.toOwnedSlice(gpa);
    }
};

const JsonClip = struct {
    id: []const u8,
    kind: []const u8,
    file: []const u8,
    title: []const u8 = "",
    sound: []const u8 = "",
    sound_review: []const u8 = "unreviewed",
    source_label: []const u8 = "",
    author: []const u8 = "",
    source_url: []const u8 = "",
    licence: []const u8 = "",
    licence_url: []const u8 = "",
    sha256: []const u8 = "",
    created: []const u8 = "",
    notes: []const u8 = "",
};
const JsonFile = struct { format: []const u8, version: u32, clips: []const JsonClip };

pub fn toJson(gpa: std.mem.Allocator, lib: *const Library) std.mem.Allocator.Error![]u8 {
    const items = try gpa.alloc(JsonClip, lib.clips.items.len);
    defer gpa.free(items);
    for (lib.clips.items, items) |c, *j| j.* = .{
        .id = c.id, .kind = @tagName(c.kind), .file = c.file, .title = c.title, .sound = c.sound,
        .sound_review = @tagName(c.sound_review), .source_label = c.source_label, .author = c.author,
        .source_url = c.source_url, .licence = c.licence, .licence_url = c.licence_url,
        .sha256 = c.sha256, .created = c.created, .notes = c.notes,
    };
    return std.json.Stringify.valueAlloc(gpa, JsonFile{ .format = format_name, .version = format_version, .clips = items }, .{ .whitespace = .indent_2 });
}

/// `diag.*` is the 1-based clip number being checked when an error is returned, else 0.
pub fn fromJson(gpa: std.mem.Allocator, bytes: []const u8, diag: *usize) LoadError!Library {
    diag.* = 0;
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
    if (f.clips.len > max_clips) return error.TooManyClips;
    var lib = Library.init(gpa);
    errdefer lib.deinit();
    for (f.clips, 1..) |j, n| {
        diag.* = n;
        try lib.add(.{
            .id = j.id,
            .kind = std.meta.stringToEnum(Kind, j.kind) orelse return error.UnknownValue,
            .file = j.file, .title = j.title, .sound = j.sound,
            .sound_review = std.meta.stringToEnum(SoundReview, j.sound_review) orelse return error.UnknownValue,
            .source_label = j.source_label, .author = j.author, .source_url = j.source_url,
            .licence = j.licence, .licence_url = j.licence_url, .sha256 = j.sha256,
            .created = j.created, .notes = j.notes,
        });
    }
    diag.* = 0;
    return lib;
}

const t = std.testing;
const good_hash = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";

fn ref(id: []const u8) Input {
    return .{ .id = id, .kind = .reference, .file = "clips/a.wav", .author = "A. Person", .source_url = "https://example.invalid/a", .licence = "CC0-1.0", .sha256 = good_hash };
}

test "a reference clip must state author, source, licence and checksum" {
    var in = ref("a");
    try validate(in);
    in.author = "  ";
    try t.expectError(error.MissingAuthor, validate(in));
    in = ref("a");
    in.source_url = "";
    try t.expectError(error.MissingSource, validate(in));
    in.source_url = "ftp://x";
    try t.expectError(error.BadSourceUrl, validate(in));
    in = ref("a");
    in.licence = "";
    try t.expectError(error.MissingLicence, validate(in));
    in = ref("a");
    in.sha256 = "ABC";
    try t.expectError(error.BadChecksum, validate(in));
    in.sha256 = good_hash[0..63] ++ "G";
    try t.expectError(error.BadChecksum, validate(in));
}

test "recordings need a creation time, not a licence" {
    var in: Input = .{ .id = "rec-1", .kind = .recording, .file = "rec/1.wav" };
    try t.expectError(error.MissingCreated, validate(in));
    in.created = "2026-12-15T19:30:00Z";
    try validate(in);
}

test "ids, paths and sound references are checked" {
    var in = ref("a");
    in.id = "";
    try t.expectError(error.EmptyId, validate(in));
    in.id = "Upper";
    try t.expectError(error.BadId, validate(in));
    in.id = ".hidden";
    try t.expectError(error.BadId, validate(in));
    for ([_][]const u8{ "../x.wav", "/etc/x.wav", "a/../b.wav", "a\\b.wav", "C:/x.wav", "a//b.wav", "x.mp3", "./x.wav", "" }) |p| {
        in = ref("a");
        in.file = p;
        try t.expectError(error.BadFile, validate(in));
    }
    in = ref("a");
    in.sound = "U+E000";
    try validate(in);
    for ([_][]const u8{ "E000", "U+e000", "U+ZZZZ", "U+110000", "U+12" }) |s| {
        in.sound = s;
        try t.expectError(error.BadSound, validate(in));
    }
}

test "library rejects duplicates, finds by sound, removes" {
    var lib = Library.init(t.allocator);
    defer lib.deinit();
    var a = ref("a");
    a.sound = "U+E000";
    try lib.add(a);
    try t.expectError(error.DuplicateId, lib.add(ref("a")));
    try lib.add(ref("b"));
    const hits = try lib.forSound(t.allocator, "U+E000");
    defer t.allocator.free(hits);
    try t.expectEqualSlices(usize, &.{0}, hits);
    try lib.remove("a");
    try t.expectError(error.NotFound, lib.remove("a"));
    try t.expectEqual(@as(usize, 1), lib.clips.items.len);
}

test "JSON round trip keeps every field; sound review defaults to unreviewed" {
    var lib = Library.init(t.allocator);
    defer lib.deinit();
    var a = ref("a");
    a.title = "A title";
    a.sound = "U+E000";
    a.source_label = "voiced bilabial nasal";
    a.notes = "n";
    try lib.add(a);
    try lib.add(.{ .id = "r", .kind = .recording, .file = "rec/r.wav", .created = "2026-12-15T19:30:00Z", .sound_review = .reviewed });
    const bytes = try toJson(t.allocator, &lib);
    defer t.allocator.free(bytes);
    var diag: usize = 0;
    var back = try fromJson(t.allocator, bytes, &diag);
    defer back.deinit();
    try t.expectEqual(@as(usize, 2), back.clips.items.len);
    try t.expectEqualStrings("voiced bilabial nasal", back.clips.items[0].source_label);
    try t.expectEqual(SoundReview.unreviewed, back.clips.items[0].sound_review);
    try t.expectEqual(SoundReview.reviewed, back.clips.items[1].sound_review);
    try t.expectEqual(Kind.recording, back.clips.items[1].kind);
}

test "loading reports which clip is bad and refuses wrong files" {
    var diag: usize = 0;
    const bad_second =
        \\{"format":"reio-clips","version":1,"clips":[
        \\{"id":"a","kind":"reference","file":"a.wav","author":"x","source_url":"https://e.invalid","licence":"CC0-1.0","sha256":"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"},
        \\{"id":"b","kind":"reference","file":"b.wav","author":"x","source_url":"https://e.invalid","sha256":"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"}]}
    ;
    try t.expectError(error.MissingLicence, fromJson(t.allocator, bad_second, &diag));
    try t.expectEqual(@as(usize, 2), diag);
    try t.expectError(error.InvalidJson, fromJson(t.allocator, "{", &diag));
    try t.expectError(error.WrongFormat, fromJson(t.allocator, "{\"format\":\"x\",\"version\":1,\"clips\":[]}", &diag));
    try t.expectError(error.UnsupportedVersion, fromJson(t.allocator, "{\"format\":\"reio-clips\",\"version\":2,\"clips\":[]}", &diag));
    try t.expectError(error.UnknownValue, fromJson(t.allocator, "{\"format\":\"reio-clips\",\"version\":1,\"clips\":[{\"id\":\"a\",\"kind\":\"weird\",\"file\":\"a.wav\"}]}", &diag));
    try t.expectError(error.InvalidUtf8, fromJson(t.allocator, "{\"format\":\"\xff\"}", &diag));
    var empty = try fromJson(t.allocator, "{\"format\":\"reio-clips\",\"version\":1,\"clips\":[]}", &diag);
    empty.deinit();
}

test "checksum matching" {
    var a = ref("a");
    const data = "hello";
    const h = sha256Hex(data);
    a.sha256 = &h;
    try t.expect(matchesChecksum(a, data));
    try t.expect(!matchesChecksum(a, "hellp"));
    a.sha256 = "";
    try t.expect(!matchesChecksum(a, data));
}

test "documentation example parses (docs/manpages/reio-clips.5.md)" {
    var diag: usize = 0;
    var lib = try fromJson(t.allocator, @embedFile("doc-clips-example"), &diag);
    defer lib.deinit();
    try t.expectEqual(@as(usize, 2), lib.clips.items.len);
    try t.expectEqual(Kind.reference, lib.clips.items[0].kind);
    try t.expectEqualStrings("CC0-1.0", lib.clips.items[0].licence);
    try t.expectEqual(Kind.recording, lib.clips.items[1].kind);
    try t.expectEqualStrings("U+E000", lib.clips.items[1].sound);
}
