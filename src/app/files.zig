// SPDX-License-Identifier: GPL-2.0-or-later
//! File helpers for the application layer (the core does no I/O).

const std = @import("std");
const Io = std.Io;

pub const max_read = 8 * 1024 * 1024;

/// Writes `bytes` to `path` atomically: a temporary file in the same directory is written and
/// flushed, then renamed over the destination. On any failure the temporary file is removed and
/// an existing destination is left untouched.
pub fn writeAtomic(io: Io, path: []const u8, bytes: []const u8) !void {
    var af = try Io.Dir.cwd().createFileAtomic(io, path, .{ .replace = true });
    defer af.deinit(io);
    try af.file.writeStreamingAll(io, bytes);
    try af.file.sync(io);
    try af.replace(io);
}

/// Whole file into memory, at most `max_read` bytes. Caller frees.
pub fn readAll(gpa: std.mem.Allocator, io: Io, path: []const u8) ![]u8 {
    return Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(max_read));
}

test "atomic write creates, replaces, and leaves no temp file" {
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    const io = std.testing.io;
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const dir_path = try tmp.dir.realPath(io, &buf);
    const path = try std.fmt.allocPrint(std.testing.allocator, "{s}/p.json", .{buf[0..dir_path]});
    defer std.testing.allocator.free(path);

    try writeAtomic(io, path, "one");
    try writeAtomic(io, path, "second");
    const got = try readAll(std.testing.allocator, io, path);
    defer std.testing.allocator.free(got);
    try std.testing.expectEqualStrings("second", got);

    var n: usize = 0;
    var it = tmp.dir.iterate();
    while (try it.next(io)) |_| n += 1;
    try std.testing.expectEqual(@as(usize, 1), n);
}

test "failed write keeps the original" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const io = std.testing.io;
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const n = try tmp.dir.realPath(io, &buf);
    const path = try std.fmt.allocPrint(std.testing.allocator, "{s}/p.json", .{buf[0..n]});
    defer std.testing.allocator.free(path);
    try writeAtomic(io, path, "keep me");
    // Directory does not exist: the write fails and must not touch anything.
    const bad = try std.fmt.allocPrint(std.testing.allocator, "{s}/missing/p.json", .{buf[0..n]});
    defer std.testing.allocator.free(bad);
    try std.testing.expect(std.meta.isError(writeAtomic(io, bad, "x")));
    const got = try readAll(std.testing.allocator, io, path);
    defer std.testing.allocator.free(got);
    try std.testing.expectEqualStrings("keep me", got);
}
