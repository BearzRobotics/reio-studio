// SPDX-License-Identifier: GPL-2.0-or-later
//! reio-studio: GUI entry point. Milestone 1 skeleton: a window that follows the GTK system theme.
//! `--help` and `--version` print to stdout and exit without touching GTK or a display.

const std = @import("std");
const gio = @import("gio2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const reio = @import("reio_core");
const config = @import("config");
const paths = @import("paths");
pub const i18n = @import("i18n");
const tr = i18n.tr;
const builtin = @import("builtin");
const ui = struct {
    const Browser = @import("browser.zig").Browser;
    const TranscriptView = @import("transcript_view.zig").TranscriptView;
    const PracticeView = @import("practice_view.zig").PracticeView;
    const AtlasView = @import("atlas_view.zig").AtlasView;
    const CharmapView = @import("charmap_view.zig").CharmapView;
    const DictionaryView = @import("dictionary_view.zig").DictionaryView;
    const AudioView = @import("audio_view.zig").AudioView;
};

const version = "0.0.3";

const help_text =
    \\Usage: reio-studio [-h | --help] [-V | --version] [DATASET.csv]
    \\
    \\Explore, compare and transcribe sounds of the RE_iO script (pre-alpha).
    \\
    \\DATASET.csv is a local glyph table in the upstream format. It overrides
    \\dataset.path in the configuration file (see reio-studio-config(5)).
    \\Without either, the bundled RE_iO Script data and font are used. Nothing
    \\is downloaded.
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
var cview: ui.CharmapView = undefined;
var cview_built = false;
var pview: ui.PracticeView = undefined;
var pview_built = false;
var audio_view: ui.AudioView = undefined;
var audio_built = false;
var audio_settings: struct {
    recordings_dir: ?[]const u8 = null,
    clips_dir: ?[]const u8 = null,
    sample_rate: u32 = config.default_sample_rate,
    max_seconds: u32 = config.default_max_recording_seconds,
    device: @import("audio").Device = .system,
} = .{};
var dictionary_path: ?[]const u8 = null;
var pdf_font_path: ?[]const u8 = null;
/// Where the bundled font copy was written (shown in the Characters tab), or null.
var font_copy_path: ?[:0]const u8 = null;

fn activate(app: *gtk.Application, _: ?*anyopaque) callconv(.c) void {
    // The installed icon (share/icons/hicolor); nothing is shown if it is not installed.
    gtk.Window.setDefaultIconName("reio-studio");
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
            _ = notebook.appendPage(root.as(gtk.Widget), gtk.Label.new(tr("Explorer").ptr).as(gtk.Widget));
            _ = notebook.appendPage(tbox.as(gtk.Widget), gtk.Label.new(tr("Transcription").ptr).as(gtk.Widget));
            aview = .{ .gpa = browser_gpa, .browser = &browser };
            if (aview.build()) |abox| {
                aview_built = true;
                _ = notebook.appendPage(abox.as(gtk.Widget), gtk.Label.new(tr("Atlas").ptr).as(gtk.Widget));
            } else |e| std.debug.print("reio-studio: cannot build the atlas: {t}\n", .{e});
            cview = .{ .gpa = browser_gpa, .browser = &browser, .font_path = font_copy_path };
            const cbox = cview.build();
            cview_built = true;
            _ = notebook.appendPage(cbox.as(gtk.Widget), gtk.Label.new(tr("Characters").ptr).as(gtk.Widget));
            pview = .{ .gpa = browser_gpa, .io = browser_io, .browser = &browser };
            const pbox = pview.build();
            pview_built = true;
            _ = notebook.appendPage(pbox.as(gtk.Widget), gtk.Label.new(tr("Practice").ptr).as(gtk.Widget));
            audio_view = .{
                .gpa = browser_gpa,
                .io = browser_io,
                .window = win,
                .browser = &browser,
                .recordings_dir = audio_settings.recordings_dir,
                .clips_dir = audio_settings.clips_dir,
                .sample_rate = audio_settings.sample_rate,
                .max_seconds = audio_settings.max_seconds,
                .device = audio_settings.device,
            };
            const audio_box = audio_view.build();
            audio_built = true;
            _ = notebook.appendPage(audio_box.as(gtk.Widget), gtk.Label.new(tr("Audio").ptr).as(gtk.Widget));
            dview = .{ .gpa = browser_gpa, .io = browser_io, .window = win, .store_path = dictionary_path };
            dview_built = true;
            const dbox = dview.build();
            _ = notebook.appendPage(dbox.as(gtk.Widget), gtk.Label.new(tr("Dictionary").ptr).as(gtk.Widget));
            win.setChild(notebook.as(gtk.Widget));
        } else |e| {
            std.debug.print("reio-studio: cannot build the view: {t}\n", .{e});
            std.process.exit(1);
        }
    } else {
        const status = gtk.Label.new(null);
        status.setXalign(0);
        status.setWrap(1);
        var buf: [2048]u8 = undefined;
        const text = i18n.fmt(&buf, tr("No dataset loaded. {problem}\nGive a CSV file as an argument or set dataset.path in the configuration file (see reio-studio-config(5))."), .{ .problem = state.problem });
        status.setText(text.ptr);
        win.setChild(status.as(gtk.Widget));
    }
    win.present();
}

/// Path of the config file in a freshly allocated string, or null if no home/config dir is known.
fn configPath(gpa: std.mem.Allocator, env: *std.process.Environ.Map) !?[]u8 {
    return paths.resolve(gpa, builtin.os.tag, env, .config_file);
}

/// Path of the dictionary store (user data), in a string owned by `alloc`, or null.
fn dictionaryPath(alloc: std.mem.Allocator, env: *std.process.Environ.Map) ?[]u8 {
    return paths.resolve(alloc, builtin.os.tag, env, .dictionary_file);
}

/// The configured audio folder if it is absolute, else the default for this platform. A relative
/// configured value is ignored with a note on stderr (it would depend on the working directory).
fn audioDir(init: std.process.Init, configured: ?[]const u8, kind: paths.Kind, key: []const u8) ?[]const u8 {
    if (configured) |c| {
        if (paths.isAbsolute(builtin.os.tag, c)) return c;
        std.debug.print("reio-studio: {s} must be an absolute path; ignoring \"{s}\" and using the default\n", .{ key, c });
    }
    return paths.resolve(init.arena.allocator(), builtin.os.tag, init.environ_map, kind);
}

/// `text` (a translation) with its `{name}` placeholders filled from `args`, in a copy owned by
/// `alloc`; null when out of memory.
fn problemText(alloc: std.mem.Allocator, text: []const u8, args: anytype) ?[]const u8 {
    var buf: [2048]u8 = undefined;
    return alloc.dupe(u8, i18n.fmt(&buf, text, args)) catch null;
}

/// Parses `bytes` into `state`; on failure fills `state.problem`. `source` is shown to the user.
fn loadBytes(init: std.process.Init, bytes: []const u8, source: []const u8) void {
    var diag: reio.dataset.Diagnostic = .{};
    state.dataset = reio.dataset.parse(init.gpa, bytes, &diag) catch |e| {
        state.problem = problemText(init.arena.allocator(), tr("{source} rejected ({error}): record {record}, field '{field}': {message}"), .{
            .source = source,
            .@"error" = @errorName(e),
            .record = diag.record,
            .field = diag.field,
            .message = diag.message,
        }) orelse tr("Dataset rejected.");
        return;
    };
    state.source = init.arena.allocator().dupe(u8, source) catch "dataset";
}

fn loadDataset(init: std.process.Init, path: []const u8) void {
    const bytes = std.Io.Dir.cwd().readFileAlloc(init.io, path, init.gpa, .limited(reio.dataset.max_input_bytes)) catch |e| {
        state.problem = problemText(init.arena.allocator(), tr("Cannot read {path}: {error}"), .{ .path = path, .@"error" = @errorName(e) }) orelse tr("Cannot read dataset file.");
        return;
    };
    defer init.gpa.free(bytes);
    loadBytes(init, bytes, path);
}

const font_file = "REiO-Script.ttf";

const native = struct {
    extern fn FcConfigAppFontAddFile(config: ?*anyopaque, file: [*:0]const u8) c_int;
    /// Process-private registration with fontconfig (nothing is installed system-wide).
    fn registerFont(gpa: std.mem.Allocator, path: []const u8) bool {
        const z = gpa.dupeSentinel(u8, path, 0) catch return false;
        defer gpa.free(z);
        return FcConfigAppFontAddFile(null, z.ptr) != 0;
    }
    /// On Windows GTK's default Pango backend (GDI) does not list fonts registered only with
    /// fontconfig, so ask for the fontconfig backend and point fontconfig at the configuration
    /// shipped in `etc\\fonts` next to the program. Must run before GTK starts. A failure only
    /// means the font may not display.
    fn selectTextBackend(init: std.process.Init) void {
        if (builtin.os.tag != .windows) return;
        // The libraries read these with the C runtime's getenv, whose copy of the environment is
        // not updated by SetEnvironmentVariableW, so go through _putenv_s.
        const win = struct {
            extern fn _putenv_s(name: [*:0]const u8, value: [*:0]const u8) c_int;
            fn set(gpa: std.mem.Allocator, name: [:0]const u8, value: []const u8) void {
                const v = gpa.dupeSentinel(u8, value, 0) catch return;
                defer gpa.free(v);
                _ = _putenv_s(name.ptr, v.ptr);
            }
        };
        win.set(init.gpa, "PANGOCAIRO_BACKEND", "fontconfig");
        const exe_dir = std.process.executableDirPathAlloc(init.io, init.gpa) catch return;
        defer init.gpa.free(exe_dir);
        const conf = std.fmt.allocPrint(init.gpa, "{s}\\etc\\fonts", .{exe_dir}) catch return;
        defer init.gpa.free(conf);
        win.set(init.gpa, "FONTCONFIG_PATH", conf);
        const file = std.fmt.allocPrint(init.gpa, "{s}\\fonts.conf", .{conf}) catch return;
        defer init.gpa.free(file);
        win.set(init.gpa, "FONTCONFIG_FILE", file);
    }
};

/// Makes the bundled font available to this process only (nothing is installed system-wide):
/// it is written under the user's cache directory and registered with the platform's font
/// system (fontconfig on every platform; on Windows GTK is switched to its fontconfig text backend). Must run before GTK/Pango first
/// lists fonts. Failure is reported on stderr and is not fatal.
fn registerBundledFont(init: std.process.Init) void {
    native.selectTextBackend(init);
    const gpa = init.gpa;
    const dir = paths.resolve(gpa, builtin.os.tag, init.environ_map, .font_cache_dir) orelse return;
    defer gpa.free(dir);
    const sep = if (builtin.os.tag == .windows) "\\" else "/";
    const path = std.fmt.allocPrint(gpa, "{s}{s}{s}", .{ dir, sep, font_file }) catch return;
    defer gpa.free(path);
    std.Io.Dir.cwd().createDirPath(init.io, dir) catch |e| {
        std.debug.print("reio-studio: cannot create {s}: {t}; glyphs may not display\n", .{ dir, e });
        return;
    };
    std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = path, .data = @embedFile("bundled-font") }) catch |e| {
        std.debug.print("reio-studio: cannot write {s}: {t}; glyphs may not display\n", .{ path, e });
        return;
    };
    font_copy_path = init.arena.allocator().dupeSentinel(u8, path, 0) catch null;
    if (!native.registerFont(gpa, path))
        std.debug.print("reio-studio: the font system refused {s}\n", .{path});
}

pub fn main(init: std.process.Init) !void {
    const argv = try init.minimal.args.toSlice(init.arena.allocator());
    var operand: ?[]const u8 = null;
    for (argv[1..]) |arg| {
        if (std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "--help")) {
            try writeStdout(init.io, help_text);
            return;
        } else if (std.mem.eql(u8, arg, "-V") or std.mem.eql(u8, arg, "--version")) {
            try writeStdout(init.io, "reio-studio " ++ version ++ "\n");
            return;
        } else if (arg.len > 0 and arg[0] == '-' or operand != null) {
            std.debug.print("reio-studio: unknown argument '{s}'\nTry 'reio-studio --help'.\n", .{arg});
            std.process.exit(2);
        } else operand = arg;
    }

    // Before anything that can fail with a message shown in the window.
    i18n.init(init.io, init.arena.allocator(), init.environ_map);

    var cfg: config.Config = .{};
    defer cfg.deinit(init.gpa);
    if (try configPath(init.gpa, init.environ_map)) |cp| {
        defer init.gpa.free(cp);
        if (std.Io.Dir.cwd().readFileAlloc(init.io, cp, init.gpa, .limited(1 << 20))) |text| {
            defer init.gpa.free(text);
            var mbuf: [256]u8 = undefined;
            var msg: []const u8 = "";
            if (config.parse(init.gpa, text, &mbuf, &msg)) |c| cfg = c else |e| {
                state.problem = problemText(init.arena.allocator(), tr("Config {path}: {error}: {message}."), .{ .path = cp, .@"error" = @errorName(e), .message = msg }) orelse tr("Bad config.");
            }
        } else |e| if (e != error.FileNotFound) {
            state.problem = problemText(init.arena.allocator(), tr("Cannot read config {path}: {error}."), .{ .path = cp, .@"error" = @errorName(e) }) orelse tr("Bad config.");
        }
    }
    browser_arena = init.arena.allocator();
    browser_gpa = init.gpa;
    browser_io = init.io;
    pdf_font_path = cfg.pdf_font_path;
    dictionary_path = dictionaryPath(init.arena.allocator(), init.environ_map);
    audio_settings.recordings_dir = audioDir(init, cfg.recordings_dir, .recordings_dir, "audio.recordings_dir");
    audio_settings.clips_dir = audioDir(init, cfg.clips_dir, .clips_dir, "audio.clips_dir");
    audio_settings.sample_rate = cfg.sample_rate;
    audio_settings.max_seconds = cfg.max_recording_seconds;
    if (init.environ_map.get("REIO_STUDIO_AUDIO")) |v| {
        if (std.mem.eql(u8, v, "null")) audio_settings.device = .null_device;
    }
    registerBundledFont(init);
    if (operand orelse cfg.dataset_path) |p| {
        loadDataset(init, p);
    } else if (state.problem.len == 0) {
        loadBytes(init, @embedFile("bundled-csv"), tr("bundled RE_iO Script data (upstream v0.0.4)"));
    }
    defer if (state.dataset) |*d| d.deinit();

    const app = gtk.Application.new("io.github.BearzRobotics.ReioStudio", .{});
    defer app.as(gobject.Object).unref();
    _ = gio.Application.signals.activate.connect(app, ?*anyopaque, &activate, null, .{});
    defer if (tview_built) tview.deinit();
    defer if (dview_built) dview.deinit();
    defer if (aview_built) aview.deinit();
    defer if (cview_built) cview.deinit();
    defer if (pview_built) pview.deinit();
    defer if (audio_built) audio_view.deinit();
    var args = [_]?[*:0]const u8{ argv[0].ptr, null };
    const status = gio.Application.run(app.as(gio.Application), 1, @ptrCast(&args));
    if (status != 0) std.process.exit(@intCast(status));
}

fn fmtZ(buf: []u8, comptime f: []const u8, args: anytype) ?[:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch null;
}

fn writeStdout(io: std.Io, text: []const u8) !void {
    if (builtin.os.tag == .windows and writeToParentConsole(text)) return;
    try std.Io.File.stdout().writeStreamingAll(io, text);
}

/// The Windows build is a GUI-subsystem program (no console window opens when it is
/// double-clicked), so it has no standard output unless the caller redirected it. For `--help`
/// and `--version` typed in a command window, attach to that window's console and write there.
/// Returns false when stdout is already usable (redirected) or there is no console to attach to.
fn writeToParentConsole(text: []const u8) bool {
    if (builtin.os.tag != .windows) return false;
    const k = struct {
        extern "kernel32" fn GetStdHandle(n: u32) callconv(.winapi) ?*anyopaque;
        extern "kernel32" fn AttachConsole(pid: u32) callconv(.winapi) c_int;
        extern "kernel32" fn CreateFileW(name: [*:0]const u16, access: u32, share: u32, sec: ?*anyopaque, disp: u32, flags: u32, tmpl: ?*anyopaque) callconv(.winapi) ?*anyopaque;
        extern "kernel32" fn WriteFile(h: ?*anyopaque, buf: [*]const u8, n: u32, written: ?*u32, ov: ?*anyopaque) callconv(.winapi) c_int;
        extern "kernel32" fn CloseHandle(h: ?*anyopaque) callconv(.winapi) c_int;
    };
    const invalid: usize = std.math.maxInt(usize);
    const cur = k.GetStdHandle(0xFFFFFFF5); // STD_OUTPUT_HANDLE
    if (cur != null and @intFromPtr(cur.?) != invalid) return false;
    if (k.AttachConsole(0xFFFFFFFF) == 0) return false; // ATTACH_PARENT_PROCESS
    const out = k.CreateFileW(std.unicode.utf8ToUtf16LeStringLiteral("CONOUT$"), 0x40000000, 2, null, 3, 0, null);
    if (out == null or @intFromPtr(out.?) == invalid) return false;
    defer _ = k.CloseHandle(out);
    var rest = text;
    while (rest.len > 0) {
        const n: u32 = @intCast(@min(rest.len, 1 << 16));
        var done: u32 = 0;
        if (k.WriteFile(out, rest.ptr, n, &done, null) == 0 or done == 0) return false;
        rest = rest[done..];
    }
    return true;
}
