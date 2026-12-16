// SPDX-License-Identifier: GPL-2.0-or-later
//! Where the program keeps its files, per operating system. GUI-free and testable headless:
//! the OS and environment are parameters.
//!
//! Linux and other POSIX systems follow the XDG Base Directory rules:
//!   config      $XDG_CONFIG_HOME/reio-studio/config.toml    (~/.config/...)
//!   dictionary  $XDG_DATA_HOME/reio-studio/dictionary.json  (~/.local/share/...)
//!   font cache  $XDG_CACHE_HOME/reio-studio                 (~/.cache/...)
//!   recordings  $XDG_DATA_HOME/reio-studio/recordings       (~/.local/share/...)
//!   clips       $XDG_DATA_HOME/reio-studio/clips
//! Windows uses the per-user application-data folders:
//!   config      %APPDATA%\reio-studio\config.toml
//!   dictionary  %APPDATA%\reio-studio\dictionary.json
//!   font cache  %LOCALAPPDATA%\reio-studio\cache
//!   recordings  %LOCALAPPDATA%\reio-studio\recordings
//!   clips       %LOCALAPPDATA%\reio-studio\clips
//! with %USERPROFILE%\AppData\Roaming and \Local as fallbacks. A relative or empty base is
//! ignored. Returns null if no usable base exists. Results are allocated with `alloc`.

const std = @import("std");

pub const Kind = enum { config_file, dictionary_file, font_cache_dir, recordings_dir, clips_dir };

pub fn isAbsolute(os: std.Target.Os.Tag, p: []const u8) bool {
    if (os == .windows) {
        if (p.len >= 3 and std.ascii.isAlphabetic(p[0]) and p[1] == ':' and (p[2] == '\\' or p[2] == '/')) return true;
        return p.len >= 2 and p[0] == '\\' and p[1] == '\\'; // UNC
    }
    return p.len > 0 and p[0] == '/';
}

fn nonEmpty(env: *const std.process.Environ.Map, name: []const u8) ?[]const u8 {
    const v = env.get(name) orelse return null;
    return if (v.len > 0) v else null;
}

pub fn resolve(alloc: std.mem.Allocator, os: std.Target.Os.Tag, env: *const std.process.Environ.Map, kind: Kind) ?[]u8 {
    if (os == .windows) {
        // Audio can be large: keep it out of the roaming profile.
        const local = kind == .font_cache_dir or kind == .recordings_dir or kind == .clips_dir;
        const primary = if (local) "LOCALAPPDATA" else "APPDATA";
        const base: []const u8 = blk: {
            if (nonEmpty(env, primary)) |b| if (isAbsolute(os, b)) break :blk b;
            const up = nonEmpty(env, "USERPROFILE") orelse return null;
            if (!isAbsolute(os, up)) return null;
            const sub = if (local) "AppData\\Local" else "AppData\\Roaming";
            return std.fmt.allocPrint(alloc, "{s}\\{s}\\reio-studio{s}", .{ up, sub, winTail(kind) }) catch null;
        };
        return std.fmt.allocPrint(alloc, "{s}\\reio-studio{s}", .{ base, winTail(kind) }) catch null;
    }
    const xdg, const fallback, const tail = switch (kind) {
        .config_file => .{ "XDG_CONFIG_HOME", ".config", "/reio-studio/config.toml" },
        .dictionary_file => .{ "XDG_DATA_HOME", ".local/share", "/reio-studio/dictionary.json" },
        .font_cache_dir => .{ "XDG_CACHE_HOME", ".cache", "/reio-studio" },
        .recordings_dir => .{ "XDG_DATA_HOME", ".local/share", "/reio-studio/recordings" },
        .clips_dir => .{ "XDG_DATA_HOME", ".local/share", "/reio-studio/clips" },
    };
    if (nonEmpty(env, xdg)) |x| if (isAbsolute(os, x)) return std.fmt.allocPrint(alloc, "{s}{s}", .{ x, tail }) catch null;
    if (nonEmpty(env, "HOME")) |h| return std.fmt.allocPrint(alloc, "{s}/{s}{s}", .{ h, fallback, tail }) catch null;
    return null;
}

fn winTail(kind: Kind) []const u8 {
    return switch (kind) {
        .config_file => "\\config.toml",
        .dictionary_file => "\\dictionary.json",
        .font_cache_dir => "\\cache",
        .recordings_dir => "\\recordings",
        .clips_dir => "\\clips",
    };
}

const t = std.testing;

fn envWith(pairs: []const [2][]const u8) !std.process.Environ.Map {
    var m: std.process.Environ.Map = .init(t.allocator);
    errdefer m.deinit();
    for (pairs) |p| try m.put(p[0], p[1]);
    return m;
}

fn expectPath(os: std.Target.Os.Tag, pairs: []const [2][]const u8, kind: Kind, want: ?[]const u8) !void {
    var m = try envWith(pairs);
    defer m.deinit();
    const got = resolve(t.allocator, os, &m, kind);
    defer if (got) |g| t.allocator.free(g);
    if (want) |w| try t.expectEqualStrings(w, got.?) else try t.expect(got == null);
}

test "linux: XDG values, fallbacks, and rejected relative values" {
    try expectPath(.linux, &.{.{ "XDG_CONFIG_HOME", "/c" }}, .config_file, "/c/reio-studio/config.toml");
    try expectPath(.linux, &.{.{ "HOME", "/h" }}, .config_file, "/h/.config/reio-studio/config.toml");
    try expectPath(.linux, &.{ .{ "XDG_DATA_HOME", "/d" }, .{ "HOME", "/h" } }, .dictionary_file, "/d/reio-studio/dictionary.json");
    try expectPath(.linux, &.{.{ "HOME", "/h" }}, .dictionary_file, "/h/.local/share/reio-studio/dictionary.json");
    try expectPath(.linux, &.{.{ "HOME", "/h" }}, .font_cache_dir, "/h/.cache/reio-studio");
    try expectPath(.linux, &.{ .{ "XDG_CACHE_HOME", "rel" }, .{ "HOME", "/h" } }, .font_cache_dir, "/h/.cache/reio-studio");
    try expectPath(.linux, &.{.{ "XDG_CONFIG_HOME", "" }}, .config_file, null);
    try expectPath(.linux, &.{}, .dictionary_file, null);
}

test "windows: APPDATA, LOCALAPPDATA, USERPROFILE fallback, rejected relative values" {
    try expectPath(.windows, &.{.{ "APPDATA", "C:\\Users\\u\\AppData\\Roaming" }}, .config_file, "C:\\Users\\u\\AppData\\Roaming\\reio-studio\\config.toml");
    try expectPath(.windows, &.{.{ "APPDATA", "C:\\R" }}, .dictionary_file, "C:\\R\\reio-studio\\dictionary.json");
    try expectPath(.windows, &.{.{ "LOCALAPPDATA", "C:\\L" }}, .font_cache_dir, "C:\\L\\reio-studio\\cache");
    try expectPath(.windows, &.{.{ "USERPROFILE", "C:\\Users\\u" }}, .config_file, "C:\\Users\\u\\AppData\\Roaming\\reio-studio\\config.toml");
    try expectPath(.windows, &.{.{ "USERPROFILE", "C:\\Users\\u" }}, .font_cache_dir, "C:\\Users\\u\\AppData\\Local\\reio-studio\\cache");
    try expectPath(.windows, &.{ .{ "APPDATA", "relative" }, .{ "USERPROFILE", "D:/Users/v" } }, .config_file, "D:/Users/v\\AppData\\Roaming\\reio-studio\\config.toml");
    try expectPath(.windows, &.{.{ "HOME", "/h" }}, .config_file, null); // POSIX variables are not used on Windows
    try expectPath(.windows, &.{.{ "APPDATA", "\\\\server\\share" }}, .config_file, "\\\\server\\share\\reio-studio\\config.toml");
}

test "audio locations" {
    try expectPath(.linux, &.{.{ "HOME", "/h" }}, .recordings_dir, "/h/.local/share/reio-studio/recordings");
    try expectPath(.linux, &.{ .{ "XDG_DATA_HOME", "/d" }, .{ "HOME", "/h" } }, .clips_dir, "/d/reio-studio/clips");
    try expectPath(.windows, &.{.{ "LOCALAPPDATA", "C:\\L" }}, .recordings_dir, "C:\\L\\reio-studio\\recordings");
    try expectPath(.windows, &.{.{ "USERPROFILE", "C:\\Users\\u" }}, .clips_dir, "C:\\Users\\u\\AppData\\Local\\reio-studio\\clips");
}

test "isAbsolute" {
    try t.expect(isAbsolute(.linux, "/a"));
    try t.expect(!isAbsolute(.linux, "a"));
    try t.expect(isAbsolute(.windows, "C:\\a"));
    try t.expect(isAbsolute(.windows, "c:/a"));
    try t.expect(!isAbsolute(.windows, "/a"));
    try t.expect(!isAbsolute(.windows, "C:a"));
}
