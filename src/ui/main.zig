// SPDX-License-Identifier: GPL-2.0-or-later
//! reio-studio: GUI entry point. Milestone 1 skeleton: a window that follows the GTK system theme.
//! `--help` and `--version` print to stdout and exit without touching GTK or a display.

const std = @import("std");
const gio = @import("gio2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");

const version = "0.0.0";

const help_text =
    \\Usage: reio-studio [-h | --help] [-V | --version]
    \\
    \\Explore, compare and transcribe sounds of the RE_iO script (pre-alpha).
    \\
    \\Options:
    \\  -h, --help     Print this help to standard output and exit.
    \\  -V, --version  Print the version and exit.
    \\
;

fn activate(app: *gtk.Application, _: ?*anyopaque) callconv(.c) void {
    const window = gtk.ApplicationWindow.new(app);
    const win = window.as(gtk.Window);
    win.setTitle("RE_iO Studio");
    win.setDefaultSize(900, 600);
    const label = gtk.Label.new("RE_iO Studio: no dataset loaded.");
    win.setChild(label.as(gtk.Widget));
    win.present();
}

pub fn main(init: std.process.Init.Minimal) !void {
    const argv = init.args.vector;
    for (argv[1..]) |arg_z| {
        const arg = std.mem.span(arg_z);
        if (std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "--help")) {
            try writeStdout(help_text);
            return;
        } else if (std.mem.eql(u8, arg, "-V") or std.mem.eql(u8, arg, "--version")) {
            try writeStdout("reio-studio " ++ version ++ "\n");
            return;
        } else {
            std.debug.print("reio-studio: unknown argument '{s}'\nTry 'reio-studio --help'.\n", .{arg});
            std.process.exit(2);
        }
    }

    const app = gtk.Application.new("org.reio.studio", .{});
    defer app.as(gobject.Object).unref();
    _ = gio.Application.signals.activate.connect(app, ?*anyopaque, &activate, null, .{});
    var args = [_]?[*:0]const u8{ argv[0], null };
    const status = gio.Application.run(app.as(gio.Application), 1, @ptrCast(&args));
    if (status != 0) std.process.exit(@intCast(status));
}

fn writeStdout(text: []const u8) !void {
    var rest = text;
    while (rest.len > 0) {
        const n = std.c.write(1, rest.ptr, rest.len);
        if (n <= 0) return error.WriteFailed;
        rest = rest[@intCast(n)..];
    }
}
