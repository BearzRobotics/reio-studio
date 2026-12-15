// SPDX-License-Identifier: GPL-2.0-or-later
//! reio-studio: GUI entry point. Milestone 1 skeleton: a window that follows the GTK system theme.
//! `--help` and `--version` print to stdout and exit without touching GTK or a display.

const std = @import("std");
const gio = @import("gio2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const reio = @import("reio_core");
const config = @import("config");

const version = "0.0.0";

const help_text =
    \\Usage: reio-studio [-h | --help] [-V | --version] [DATASET.csv]
    \\
    \\Explore, compare and transcribe sounds of the RE_iO script (pre-alpha).
    \\
    \\DATASET.csv is a local glyph table in the upstream format. It overrides
    \\dataset.path in ~/.config/reio-studio/config.toml. Nothing is downloaded.
    \\
    \\Options:
    \\  -h, --help     Print this help to standard output and exit.
    \\  -V, --version  Print the version and exit.
    \\
;

/// What the window shows. Lives for the whole run (set before the GTK loop starts).
const State = struct {
    dataset: ?reio.dataset.Dataset = null,
    /// Where the dataset came from, or what went wrong (borrowed, process lifetime).
    source: []const u8 = "",
    problem: []const u8 = "",
};
var state: State = .{};

fn activate(app: *gtk.Application, _: ?*anyopaque) callconv(.c) void {
    const window = gtk.ApplicationWindow.new(app);
    const win = window.as(gtk.Window);
    win.setTitle("RE_iO Studio");
    win.setDefaultSize(900, 600);

    const box = gtk.Box.new(.vertical, 6);
    const status = gtk.Label.new(null);
    status.setXalign(0);
    status.setWrap(1);
    status.setSelectable(0);
    box.append(status.as(gtk.Widget));

    if (state.dataset) |ds| {
        var attested: usize = 0;
        for (ds.sounds) |snd| attested += @intFromBool(snd.attested);
        var buf: [1024]u8 = undefined;
        const text = fmtZ(&buf, "{s}: {d} sounds, {d} marked attested (upstream assertion, not verified). " ++
            "Voicing labels are upstream's unconfirmed inference. No IPA mappings are available.", .{ state.source, ds.sounds.len, attested }) orelse "dataset loaded";
        status.setText(text.ptr);

        const list = gtk.ListBox.new();
        list.setSelectionMode(.browse);
        for (ds.sounds) |snd| {
            var rb: [512]u8 = undefined;
            const row = fmtZ(&rb, "U+{X:0>4}  {s}  {s} / {s} / {s}{s}", .{
                snd.codepoint,                            snd.typing_code, snd.place_name, snd.manner, snd.voicing,
                if (snd.attested) "  [attested]" else "",
            }) orelse continue;
            const l = gtk.Label.new(row.ptr);
            l.setXalign(0);
            list.append(l.as(gtk.Widget));
        }
        const scroll = gtk.ScrolledWindow.new();
        scroll.setChild(list.as(gtk.Widget));
        scroll.as(gtk.Widget).setVexpand(1);
        box.append(scroll.as(gtk.Widget));
    } else {
        var buf: [1024]u8 = undefined;
        const text = fmtZ(&buf, "No dataset loaded. {s}\nGive a CSV file as an argument or set dataset.path in " ++
            "~/.config/reio-studio/config.toml.", .{state.problem}) orelse "No dataset loaded.";
        status.setText(text.ptr);
    }
    win.setChild(box.as(gtk.Widget));
    win.present();
}

/// Path of the config file in a freshly allocated string, or null if no home/config dir is known.
fn configPath(gpa: std.mem.Allocator, env: *std.process.Environ.Map) !?[]u8 {
    if (env.get("XDG_CONFIG_HOME")) |x| if (x.len > 0 and x[0] == '/')
        return try std.fmt.allocPrint(gpa, "{s}/reio-studio/config.toml", .{x});
    if (env.get("HOME")) |h| if (h.len > 0)
        return try std.fmt.allocPrint(gpa, "{s}/.config/reio-studio/config.toml", .{h});
    return null;
}

fn loadDataset(init: std.process.Init, path: []const u8) void {
    const gpa = init.gpa;
    const bytes = std.Io.Dir.cwd().readFileAlloc(init.io, path, gpa, .limited(reio.dataset.max_input_bytes)) catch |e| {
        state.problem = std.fmt.allocPrint(init.arena.allocator(), "Cannot read {s}: {t}", .{ path, e }) catch "Cannot read dataset file.";
        return;
    };
    defer gpa.free(bytes);
    var diag: reio.dataset.Diagnostic = .{};
    state.dataset = reio.dataset.parse(gpa, bytes, &diag) catch |e| {
        state.problem = std.fmt.allocPrint(init.arena.allocator(), "{s} rejected ({t}): record {d}, field '{s}': {s}", .{ path, e, diag.record, diag.field, diag.message }) catch "Dataset rejected.";
        return;
    };
    state.source = init.arena.allocator().dupe(u8, path) catch "dataset";
}

pub fn main(init: std.process.Init) !void {
    const argv = init.minimal.args.vector;
    var operand: ?[]const u8 = null;
    for (argv[1..]) |arg_z| {
        const arg = std.mem.span(arg_z);
        if (std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "--help")) {
            try writeStdout(help_text);
            return;
        } else if (std.mem.eql(u8, arg, "-V") or std.mem.eql(u8, arg, "--version")) {
            try writeStdout("reio-studio " ++ version ++ "\n");
            return;
        } else if (arg.len > 0 and arg[0] == '-' or operand != null) {
            std.debug.print("reio-studio: unknown argument '{s}'\nTry 'reio-studio --help'.\n", .{arg});
            std.process.exit(2);
        } else operand = arg;
    }

    var cfg: config.Config = .{};
    defer cfg.deinit(init.gpa);
    if (operand == null) {
        if (try configPath(init.gpa, init.environ_map)) |cp| {
            defer init.gpa.free(cp);
            if (std.Io.Dir.cwd().readFileAlloc(init.io, cp, init.gpa, .limited(1 << 20))) |text| {
                defer init.gpa.free(text);
                var mbuf: [256]u8 = undefined;
                var msg: []const u8 = "";
                if (config.parse(init.gpa, text, &mbuf, &msg)) |c| cfg = c else |e| {
                    state.problem = std.fmt.allocPrint(init.arena.allocator(), "Config {s}: {t}: {s}.", .{ cp, e, msg }) catch "Bad config.";
                }
            } else |e| if (e != error.FileNotFound) {
                state.problem = std.fmt.allocPrint(init.arena.allocator(), "Cannot read config {s}: {t}.", .{ cp, e }) catch "Bad config.";
            }
        }
    }
    if (operand orelse cfg.dataset_path) |p| loadDataset(init, p);
    defer if (state.dataset) |*d| d.deinit();

    const app = gtk.Application.new("org.reio.studio", .{});
    defer app.as(gobject.Object).unref();
    _ = gio.Application.signals.activate.connect(app, ?*anyopaque, &activate, null, .{});
    var args = [_]?[*:0]const u8{ argv[0], null };
    const status = gio.Application.run(app.as(gio.Application), 1, @ptrCast(&args));
    if (status != 0) std.process.exit(@intCast(status));
}

fn fmtZ(buf: []u8, comptime f: []const u8, args: anytype) ?[:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch null;
}

fn writeStdout(text: []const u8) !void {
    var rest = text;
    while (rest.len > 0) {
        const n = std.c.write(1, rest.ptr, rest.len);
        if (n <= 0) return error.WriteFailed;
        rest = rest[@intCast(n)..];
    }
}
