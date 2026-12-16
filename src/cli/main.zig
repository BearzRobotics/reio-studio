// SPDX-License-Identifier: GPL-2.0-or-later
//! reio-cli entry point: collects arguments, runs `cli.run`, then writes the buffered streams.
//! Streams are written only after the run so a failed run leaves standard output untouched.

const std = @import("std");
const cli = @import("cli.zig");

/// Best effort: a closed pipe or full disk cannot be reported anywhere else.
fn writeAll(io: std.Io, file: std.Io.File, text: []const u8) void {
    file.writeStreamingAll(io, text) catch {};
}

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    const argv = try init.minimal.args.toSlice(arena); // portable: WTF-16 command line on Windows
    const args = try arena.alloc([]const u8, argv.len - 1);
    for (argv[1..], args) |a, *d| d.* = a;

    var out: std.Io.Writer.Allocating = .init(init.gpa);
    defer out.deinit();
    var err: std.Io.Writer.Allocating = .init(init.gpa);
    defer err.deinit();
    const status = cli.run(init.gpa, init.io, init.environ_map, args, &out.writer, &err.writer) catch |e| {
        writeAll(init.io, std.Io.File.stderr(), "reio-cli: internal error: ");
        writeAll(init.io, std.Io.File.stderr(), @errorName(e));
        writeAll(init.io, std.Io.File.stderr(), "\n");
        return 1;
    };
    writeAll(init.io, std.Io.File.stdout(), out.written());
    writeAll(init.io, std.Io.File.stderr(), err.written());
    return status;
}
