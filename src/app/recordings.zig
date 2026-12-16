// SPDX-License-Identifier: GPL-2.0-or-later
//! The on-disk clip store: a directory holding WAV files and a `library.json` manifest
//! (format in `src/core/clips.zig`). Used twice: for the user's own recordings and for the
//! reference-clip library the user has added.
//!
//! Rules kept here:
//!  * every file is written atomically (`files.writeAtomic`);
//!  * a manifest that cannot be read is never overwritten (`error.BadManifest`), so a damaged
//!    store is not silently replaced by an empty one;
//!  * the WAV is written before the manifest names it, and removed again if the manifest write
//!    fails; deleting removes the manifest entry first, then the file.

const std = @import("std");
const core = @import("reio_core");
const files = @import("files");
const clips = core.clips;
const wav = core.wav;
const Io = std.Io;

pub const manifest_name = "library.json";

pub const Error = error{
    BadManifest,
    NotFound,
    ChecksumMismatch,
    NotAWavFile,
    StorageFailed,
    OutOfMemory,
} || clips.Error;

pub const Store = struct {
    gpa: std.mem.Allocator,
    io: Io,
    /// Absolute directory, owned.
    dir: []u8,
    lib: clips.Library,

    /// Creates the directory if needed and loads the manifest. A missing manifest is an empty
    /// library; an unreadable one is `error.BadManifest` and `message` says why.
    pub fn open(gpa: std.mem.Allocator, io: Io, dir: []const u8, message: *[]const u8) Error!Store {
        message.* = "";
        Io.Dir.cwd().createDirPath(io, dir) catch {
            message.* = "the folder could not be created";
            return error.StorageFailed;
        };
        const path = try std.fs.path.join(gpa, &.{ dir, manifest_name });
        defer gpa.free(path);
        const owned = try gpa.dupe(u8, dir);
        errdefer gpa.free(owned);
        const bytes = files.readAll(gpa, io, path) catch |e| switch (e) {
            error.FileNotFound => return .{ .gpa = gpa, .io = io, .dir = owned, .lib = clips.Library.init(gpa) },
            error.OutOfMemory => return error.OutOfMemory,
            else => {
                message.* = "the manifest could not be read (too big or not readable)";
                return error.BadManifest;
            },
        };
        defer gpa.free(bytes);
        var diag: usize = 0;
        const lib = clips.fromJson(gpa, bytes, &diag) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            else => {
                message.* = if (diag != 0) "a clip in the manifest is invalid" else "the manifest is not a valid clip library";
                return error.BadManifest;
            },
        };
        return .{ .gpa = gpa, .io = io, .dir = owned, .lib = lib };
    }

    pub fn deinit(self: *Store) void {
        self.lib.deinit();
        self.gpa.free(self.dir);
        self.* = undefined;
    }

    fn pathOf(self: *const Store, rel: []const u8) Error![]u8 {
        return std.fs.path.join(self.gpa, &.{ self.dir, rel });
    }

    fn writeManifest(self: *Store) Error!void {
        const json = try clips.toJson(self.gpa, &self.lib);
        defer self.gpa.free(json);
        const path = try self.pathOf(manifest_name);
        defer self.gpa.free(path);
        files.writeAtomic(self.io, path, json) catch return error.StorageFailed;
    }

    /// Saves a recording. `sound` is `U+XXXX` or empty; the link is the user's claim and is stored
    /// as unreviewed. Returns the new clip's id (owned by the library; valid until the next change).
    pub fn saveRecording(self: *Store, samples: []const i16, rate: u32, channels: u16, sound: []const u8, title: []const u8) Error![]const u8 {
        const bytes = wav.encode(self.gpa, rate, channels, samples) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.NotAWavFile,
        };
        defer self.gpa.free(bytes);
        var stamp: [20]u8 = undefined;
        const created = isoUtc(&stamp, Io.Clock.real.now(self.io).toSeconds());
        var id_buf: [40]u8 = undefined;
        var n: u32 = 1;
        const id: []const u8 = while (n < 10_000) : (n += 1) {
            const cand = std.fmt.bufPrint(&id_buf, "rec-{s}-{d}", .{ compact(created), n }) catch unreachable;
            if (self.lib.find(cand) == null) break cand;
        } else return error.DuplicateId;
        const file_buf = try std.fmt.allocPrint(self.gpa, "{s}.wav", .{id});
        defer self.gpa.free(file_buf);
        const hash = clips.sha256Hex(bytes);
        try self.lib.add(.{ .id = id, .kind = .recording, .file = file_buf, .title = title, .sound = sound, .created = created, .sha256 = &hash });
        errdefer _ = self.lib.remove(id) catch {};
        const path = try self.pathOf(file_buf);
        defer self.gpa.free(path);
        files.writeAtomic(self.io, path, bytes) catch return error.StorageFailed;
        self.writeManifest() catch |e| {
            Io.Dir.cwd().deleteFile(self.io, path) catch {};
            return e;
        };
        return self.lib.clips.items[self.lib.find(id).?].id;
    }

    /// Adds a clip made by someone else. The caller provides the file's bytes and the provenance;
    /// the bytes must be a WAV this program can read, and the checksum is computed here.
    pub fn importReference(self: *Store, bytes: []const u8, meta: clips.Input) Error!void {
        _ = wav.inspect(bytes) catch return error.NotAWavFile;
        const hash = clips.sha256Hex(bytes);
        var in = meta;
        in.kind = .reference;
        in.sha256 = &hash;
        try self.lib.add(in);
        errdefer _ = self.lib.remove(meta.id) catch {};
        const path = try self.pathOf(meta.file);
        defer self.gpa.free(path);
        if (std.fs.path.dirname(meta.file)) |sub| {
            const sp = try self.pathOf(sub);
            defer self.gpa.free(sp);
            Io.Dir.cwd().createDirPath(self.io, sp) catch return error.StorageFailed;
        }
        files.writeAtomic(self.io, path, bytes) catch return error.StorageFailed;
        self.writeManifest() catch |e| {
            Io.Dir.cwd().deleteFile(self.io, path) catch {};
            return e;
        };
    }

    /// Removes the manifest entry, then deletes the file. If only the file deletion fails the
    /// entry is already gone and `error.StorageFailed` is returned: the file is left behind.
    pub fn delete(self: *Store, id: []const u8) Error!void {
        const i = self.lib.find(id) orelse return error.NotFound;
        const file = try self.gpa.dupe(u8, self.lib.clips.items[i].file);
        defer self.gpa.free(file);
        try self.lib.remove(id);
        try self.writeManifest();
        const path = try self.pathOf(file);
        defer self.gpa.free(path);
        Io.Dir.cwd().deleteFile(self.io, path) catch return error.StorageFailed;
    }

    /// Reads and decodes a clip. For a clip with a checksum, the file must still match it.
    pub fn load(self: *Store, id: []const u8) Error!wav.Clip {
        const i = self.lib.find(id) orelse return error.NotFound;
        const c = self.lib.clips.items[i];
        const path = try self.pathOf(c.file);
        defer self.gpa.free(path);
        const bytes = files.readAll(self.gpa, self.io, path) catch return error.StorageFailed;
        defer self.gpa.free(bytes);
        if (c.sha256.len != 0 and !clips.matchesChecksum(c, bytes)) return error.ChecksumMismatch;
        return wav.parse(self.gpa, bytes) catch |e| switch (e) {
            error.OutOfMemory => error.OutOfMemory,
            else => error.NotAWavFile,
        };
    }
};

/// `YYYY-MM-DDTHH:MM:SSZ` for a Unix time in seconds (UTC).
pub fn isoUtc(buf: *[20]u8, unix_seconds: i64) []const u8 {
    const secs: u64 = @intCast(@max(unix_seconds, 0));
    const es = std.time.epoch.EpochSeconds{ .secs = secs };
    const day = es.getEpochDay();
    const yd = day.calculateYearDay();
    const md = yd.calculateMonthDay();
    const ds = es.getDaySeconds();
    return std.fmt.bufPrint(buf, "{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}Z", .{
        yd.year, md.month.numeric(), md.day_index + 1, ds.getHoursIntoDay(), ds.getMinutesIntoHour(), ds.getSecondsIntoMinute(),
    }) catch unreachable;
}

/// `2026-12-15T19:30:00Z` -> `20261215-193000`.
fn compact(iso: []const u8) []const u8 {
    const S = struct {
        var buf: [16]u8 = undefined;
    };
    var n: usize = 0;
    for (iso) |c| {
        if (c == 'T') {
            S.buf[n] = '-';
            n += 1;
        } else if (std.ascii.isDigit(c)) {
            S.buf[n] = c;
            n += 1;
        }
    }
    return S.buf[0..n];
}

const t = std.testing;

fn tmpPath(tmp: *std.testing.TmpDir, buf: []u8) ![]const u8 {
    const n = try tmp.dir.realPath(t.io, buf);
    return buf[0..n];
}

test "isoUtc" {
    var b: [20]u8 = undefined;
    try t.expectEqualStrings("1970-01-01T00:00:00Z", isoUtc(&b, 0));
    try t.expectEqualStrings("2026-12-15T19:30:05Z", isoUtc(&b, 1797363005));
    try t.expectEqualStrings("2000-02-29T23:59:59Z", isoUtc(&b, 951868799));
}

test "save, reopen, load, delete a recording" {
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var pb: [std.fs.max_path_bytes]u8 = undefined;
    const dir = try std.fs.path.join(t.allocator, &.{ try tmpPath(&tmp, &pb), "rec" });
    defer t.allocator.free(dir);
    var msg: []const u8 = "";

    var s = try Store.open(t.allocator, t.io, dir, &msg);
    const samples = [_]i16{ 1, 2, 3, 4, 5, 6, 7, 8 };
    const id = try t.allocator.dupe(u8, try s.saveRecording(&samples, 16000, 1, "U+E000", "first try"));
    defer t.allocator.free(id);
    try t.expect(std.mem.startsWith(u8, id, "rec-"));
    s.deinit();

    var s2 = try Store.open(t.allocator, t.io, dir, &msg);
    defer s2.deinit();
    try t.expectEqual(@as(usize, 1), s2.lib.clips.items.len);
    try t.expectEqualStrings("U+E000", s2.lib.clips.items[0].sound);
    try t.expectEqual(clips.SoundReview.unreviewed, s2.lib.clips.items[0].sound_review);
    var c = try s2.load(id);
    try t.expectEqualSlices(i16, &samples, c.samples);
    c.deinit(t.allocator);

    // A second recording in the same second gets a different id.
    const id2 = try t.allocator.dupe(u8, try s2.saveRecording(&samples, 16000, 1, "", ""));
    defer t.allocator.free(id2);
    try t.expect(!std.mem.eql(u8, id, id2));

    try s2.delete(id);
    try t.expectError(error.NotFound, s2.load(id));
    try t.expectEqual(@as(usize, 1), s2.lib.clips.items.len);
}

test "a damaged manifest is refused and left untouched" {
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var pb: [std.fs.max_path_bytes]u8 = undefined;
    const dir = try tmpPath(&tmp, &pb);
    const mp = try std.fs.path.join(t.allocator, &.{ dir, manifest_name });
    defer t.allocator.free(mp);
    try files.writeAtomic(t.io, mp, "{ not json");
    var msg: []const u8 = "";
    try t.expectError(error.BadManifest, Store.open(t.allocator, t.io, dir, &msg));
    try t.expect(msg.len > 0);
    const after = try files.readAll(t.allocator, t.io, mp);
    defer t.allocator.free(after);
    try t.expectEqualStrings("{ not json", after);
}

test "reference import: provenance required, checksum computed, tampering detected" {
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var pb: [std.fs.max_path_bytes]u8 = undefined;
    const dir = try tmpPath(&tmp, &pb);
    var msg: []const u8 = "";
    var s = try Store.open(t.allocator, t.io, dir, &msg);
    defer s.deinit();
    const bytes = try wav.encode(t.allocator, 16000, 1, &[_]i16{ 9, 8, 7, 6 });
    defer t.allocator.free(bytes);

    const meta: clips.Input = .{ .id = "ex1", .kind = .reference, .file = "ref/ex1.wav", .author = "Example Author", .source_url = "https://example.invalid/ex1", .licence = "CC0-1.0" };
    var missing = meta;
    missing.licence = "";
    try t.expectError(error.MissingLicence, s.importReference(bytes, missing));
    try t.expectError(error.NotAWavFile, s.importReference("not audio", meta));
    try t.expectEqual(@as(usize, 0), s.lib.clips.items.len);

    try s.importReference(bytes, meta);
    var c = try s.load("ex1");
    c.deinit(t.allocator);

    // Change the stored file: load must notice.
    const fp = try std.fs.path.join(t.allocator, &.{ dir, "ref/ex1.wav" });
    defer t.allocator.free(fp);
    const other = try wav.encode(t.allocator, 16000, 1, &[_]i16{ 1, 1, 1, 1 });
    defer t.allocator.free(other);
    try files.writeAtomic(t.io, fp, other);
    try t.expectError(error.ChecksumMismatch, s.load("ex1"));
}
