// SPDX-License-Identifier: GPL-2.0-or-later
//! reio-studio: GUI entry point. Milestone 1 skeleton: a window that follows the GTK system theme.
//! `--help` and `--version` print to stdout and exit without touching GTK or a display.

const std = @import("std");
const gio = @import("gio2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const reio = @import("reio_core");
const config = @import("config");
const ui = struct {
    const Browser = @import("browser.zig").Browser;
    const TranscriptView = @import("transcript_view.zig").TranscriptView;
    const AtlasView = @import("atlas_view.zig").AtlasView;
    const DictionaryView = @import("dictionary_view.zig").DictionaryView;
};

const version = "0.0.0";

const help_text =
    \\Usage: reio-studio [-h | --help] [-V | --version] [DATASET.csv]
    \\
    \\Explore, compare and transcribe sounds of the RE_iO script (pre-alpha).
    \\
    \\DATASET.csv is a local glyph table in the upstream format. It overrides
    \\dataset.path in ~/.config/reio-studio/config.toml. Without either, the
    \\bundled RE_iO Script data and font are used. Nothing is downloaded.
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

var browser: ui.Browser = undefined;
var browser_arena: std.mem.Allocator = undefined;
var browser_gpa: std.mem.Allocator = undefined;
var browser_io: std.Io = undefined;
var tview: ui.TranscriptView = undefined;
var tview_built = false;
var dview: ui.DictionaryView = undefined;
var dview_built = false;
var aview: ui.AtlasView = undefined;
var aview_built = false;
var dictionary_path: ?[]const u8 = null;
var pdf_font_path: ?[]const u8 = null;

fn activate(app: *gtk.Application, _: ?*anyopaque) callconv(.c) void {
    const window = gtk.ApplicationWindow.new(app);
    const win = window.as(gtk.Window);
    win.setTitle("RE_iO Studio");
    win.setDefaultSize(1000, 700);

    if (state.dataset) |*ds| {
        browser = .{ .gpa = browser_gpa, .ds = ds, .source = state.source };
        if (browser.build(browser_arena, win.as(gtk.Widget))) |root| {
            tview = .{ .gpa = browser_gpa, .io = browser_io, .browser = &browser, .window = win, .pdf_font_path = pdf_font_path, .t = undefined };
            tview_built = true;
            const tbox = tview.build();
            const notebook = gtk.Notebook.new();
            _ = notebook.appendPage(root.as(gtk.Widget), gtk.Label.new("Explorer").as(gtk.Widget));
            _ = notebook.appendPage(tbox.as(gtk.Widget), gtk.Label.new("Transcription").as(gtk.Widget));
            aview = .{ .gpa = browser_gpa, .browser = &browser };
            if (aview.build()) |abox| {
                aview_built = true;
                _ = notebook.appendPage(abox.as(gtk.Widget), gtk.Label.new("Atlas").as(gtk.Widget));
            } else |e| std.debug.print("reio-studio: cannot build the atlas: {t}\n", .{e});
            dview = .{ .gpa = browser_gpa, .io = browser_io, .window = win, .store_path = dictionary_path };
            dview_built = true;
            const dbox = dview.build();
            _ = notebook.appendPage(dbox.as(gtk.Widget), gtk.Label.new("Dictionary").as(gtk.Widget));
            win.setChild(notebook.as(gtk.Widget));
        } else |e| {
            std.debug.print("reio-studio: cannot build the view: {t}\n", .{e});
            std.process.exit(1);
        }
    } else {
        const status = gtk.Label.new(null);
        status.setXalign(0);
        status.setWrap(1);
        var buf: [1024]u8 = undefined;
        const text = fmtZ(&buf, "No dataset loaded. {s}\nGive a CSV file as an argument or set dataset.path in " ++
            "~/.config/reio-studio/config.toml.", .{state.problem}) orelse "No dataset loaded.";
        status.setText(text.ptr);
        win.setChild(status.as(gtk.Widget));
    }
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

/// Path of the dictionary store (user data), in a string owned by `alloc`, or null.
fn dictionaryPath(alloc: std.mem.Allocator, env: *std.process.Environ.Map) ?[]u8 {
    if (env.get("XDG_DATA_HOME")) |x| if (x.len > 0 and x[0] == '/')
        return std.fmt.allocPrint(alloc, "{s}/reio-studio/dictionary.json", .{x}) catch null;
    if (env.get("HOME")) |h| if (h.len > 0)
        return std.fmt.allocPrint(alloc, "{s}/.local/share/reio-studio/dictionary.json", .{h}) catch null;
    return null;
}

/// Parses `bytes` into `state`; on failure fills `state.problem`. `source` is shown to the user.
fn loadBytes(init: std.process.Init, bytes: []const u8, source: []const u8) void {
    var diag: reio.dataset.Diagnostic = .{};
    state.dataset = reio.dataset.parse(init.gpa, bytes, &diag) catch |e| {
        state.problem = std.fmt.allocPrint(init.arena.allocator(), "{s} rejected ({t}): record {d}, field '{s}': {s}", .{ source, e, diag.record, diag.field, diag.message }) catch "Dataset rejected.";
        return;
    };
    state.source = init.arena.allocator().dupe(u8, source) catch "dataset";
}

fn loadDataset(init: std.process.Init, path: []const u8) void {
    const bytes = std.Io.Dir.cwd().readFileAlloc(init.io, path, init.gpa, .limited(reio.dataset.max_input_bytes)) catch |e| {
        state.problem = std.fmt.allocPrint(init.arena.allocator(), "Cannot read {s}: {t}", .{ path, e }) catch "Cannot read dataset file.";
        return;
    };
    defer init.gpa.free(bytes);
    loadBytes(init, bytes, path);
}

extern fn FcConfigAppFontAddFile(config: ?*anyopaque, file: [*:0]const u8) c_int;

/// Makes the bundled font available to this process only (nothing is installed system-wide):
/// it is written under the user's cache directory and registered with fontconfig. Must run
/// before GTK/Pango first lists fonts. Failure is reported on stderr and is not fatal.
fn registerBundledFont(init: std.process.Init) void {
    const gpa = init.gpa;
    const base = blk: {
        if (init.environ_map.get("XDG_CACHE_HOME")) |x| if (x.len > 0 and x[0] == '/') break :blk gpa.dupe(u8, x) catch return;
        const h = init.environ_map.get("HOME") orelse return;
        break :blk std.fmt.allocPrint(gpa, "{s}/.cache", .{h}) catch return;
    };
    defer gpa.free(base);
    const dir = std.fmt.allocPrint(gpa, "{s}/reio-studio", .{base}) catch return;
    defer gpa.free(dir);
    const path = std.fmt.allocPrintSentinel(gpa, "{s}/REiO-Script.ttf", .{dir}, 0) catch return;
    defer gpa.free(path);
    std.Io.Dir.cwd().createDirPath(init.io, dir) catch |e| {
        std.debug.print("reio-studio: cannot create {s}: {t}; glyphs may not display\n", .{ dir, e });
        return;
    };
    std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = path, .data = @embedFile("bundled-font") }) catch |e| {
        std.debug.print("reio-studio: cannot write {s}: {t}; glyphs may not display\n", .{ path, e });
        return;
    };
    if (FcConfigAppFontAddFile(null, path.ptr) == 0)
        std.debug.print("reio-studio: fontconfig refused {s}\n", .{path});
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
    browser_arena = init.arena.allocator();
    browser_gpa = init.gpa;
    browser_io = init.io;
    pdf_font_path = cfg.pdf_font_path;
    dictionary_path = dictionaryPath(init.arena.allocator(), init.environ_map);
    registerBundledFont(init);
    if (operand orelse cfg.dataset_path) |p| {
        loadDataset(init, p);
    } else if (state.problem.len == 0) {
        loadBytes(init, @embedFile("bundled-csv"), "bundled RE_iO Script data (upstream v0.0.4)");
    }
    defer if (state.dataset) |*d| d.deinit();

    const app = gtk.Application.new("org.reio.studio", .{});
    defer app.as(gobject.Object).unref();
    _ = gio.Application.signals.activate.connect(app, ?*anyopaque, &activate, null, .{});
    defer if (tview_built) tview.deinit();
    defer if (dview_built) dview.deinit();
    defer if (aview_built) aview.deinit();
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
