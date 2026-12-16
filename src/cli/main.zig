// SPDX-License-Identifier: GPL-2.0-or-later
//! reio-cli entry point: collects arguments, runs `cli.run`, then writes the buffered streams.
//! Streams are written only after the run so a failed run leaves standard output untouched.

const std = @import("std");
const cli = @import("cli.zig");

fn writeFd(fd: c_int, text: []const u8) void {
    var rest = text;
    while (rest.len > 0) {
        const n = std.c.write(fd, rest.ptr, rest.len);
        if (n <= 0) return;
        rest = rest[@intCast(n)..];
    }
}

pub fn main(init: std.process.Init) !u8 {
    const argv = init.minimal.args.vector;
    const arena = init.arena.allocator();
    const args = try arena.alloc([]const u8, argv.len - 1);
    for (argv[1..], args) |a, *d| d.* = std.mem.span(a);

    var out: std.Io.Writer.Allocating = .init(init.gpa);
    defer out.deinit();
    var err: std.Io.Writer.Allocating = .init(init.gpa);
    defer err.deinit();
    const status = cli.run(init.gpa, init.io, init.environ_map, args, &out.writer, &err.writer) catch |e| {
        writeFd(2, "reio-cli: internal error: ");
        writeFd(2, @errorName(e));
        writeFd(2, "\n");
        return 1;
    };
    writeFd(1, out.written());
    writeFd(2, err.written());
    return status;
}
