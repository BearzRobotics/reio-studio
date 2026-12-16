// SPDX-License-Identifier: GPL-2.0-or-later
//! Application configuration: `$XDG_CONFIG_HOME/reio-studio/config.toml`
//! (default `~/.config/reio-studio/config.toml`), parsed with toml-zig.
//!
//! ```toml
//! [dataset]
//! path = "/home/me/reio/REiO-Script-glyphs.csv"   # local file the user supplies
//!
//! [pdf]
//! font = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"   # TrueType font for IPA etc. in PDF export
//!
//! [audio]
//! recordings_dir = "/home/me/reio-recordings"   # where your own recordings are saved
//! clips_dir = "/home/me/reio-clips"             # reference clips you added, with their manifest
//! sample_rate = 44100                           # 16000, 22050, 44100 or 48000
//! max_recording_seconds = 120                   # 1 to 600
//! ```
//!
//! Unknown keys are ignored. A key with the wrong type is an error, not silently defaulted.

const std = @import("std");
const toml = @import("toml");

pub const Config = struct {
    /// Owned by the caller's allocator; null when not configured.
    dataset_path: ?[]const u8 = null,
    /// TrueType font for transcript characters outside WinAnsi in PDF export; null if unset.
    pdf_font_path: ?[]const u8 = null,
    /// Absolute directory for the user's recordings; null = the default location (paths.zig).
    recordings_dir: ?[]const u8 = null,
    /// Absolute directory of the reference-clip library; null = the default location.
    clips_dir: ?[]const u8 = null,
    sample_rate: u32 = default_sample_rate,
    max_recording_seconds: u32 = default_max_recording_seconds,

    pub fn deinit(self: *Config, gpa: std.mem.Allocator) void {
        if (self.dataset_path) |p| gpa.free(p);
        if (self.pdf_font_path) |p| gpa.free(p);
        if (self.recordings_dir) |p| gpa.free(p);
        if (self.clips_dir) |p| gpa.free(p);
        self.* = .{};
    }
};

pub const default_sample_rate: u32 = 44100;
pub const default_max_recording_seconds: u32 = 120;
pub const sample_rates = [_]u32{ 16000, 22050, 44100, 48000 };

pub const Error = error{ BadToml, WrongType, EmptyPath, OutOfRange, OutOfMemory };

/// `message` is filled with a short diagnostic (static text or a slice of `buf`).
pub fn parse(gpa: std.mem.Allocator, text: []const u8, buf: []u8, message: *[]const u8) Error!Config {
    var diag: toml.Diagnostic = .{};
    // Tight limits: this is a small hand-edited file.
    var doc = toml.Document.parse(gpa, text, .{ .max_bytes = 1 << 20, .max_depth = 8, .max_key_depth = 8 }, &diag) catch |e| switch (e) {
        error.OutOfMemory => return error.OutOfMemory,
        else => {
            message.* = std.fmt.bufPrint(buf, "{f}", .{diag}) catch "invalid TOML";
            return error.BadToml;
        },
    };
    defer doc.deinit();

    var cfg: Config = .{};
    if (doc.root.get("dataset")) |dv| {
        const table = switch (dv) {
            .table => |tb| tb,
            else => {
                message.* = "[dataset] must be a table";
                return error.WrongType;
            },
        };
        if (table.get("path")) |pv| switch (pv) {
            .string => |s| {
                if (s.len == 0) {
                    message.* = "dataset.path must not be empty";
                    return error.EmptyPath;
                }
                cfg.dataset_path = try gpa.dupe(u8, s);
            },
            else => {
                message.* = "dataset.path must be a string";
                return error.WrongType;
            },
        };
    }
    if (doc.root.get("pdf")) |pv| {
        const table = switch (pv) {
            .table => |tb| tb,
            else => {
                message.* = "[pdf] must be a table";
                return error.WrongType;
            },
        };
        if (table.get("font")) |fv| switch (fv) {
            .string => |s| {
                if (s.len == 0) {
                    message.* = "pdf.font must not be empty";
                    return error.EmptyPath;
                }
                cfg.pdf_font_path = try gpa.dupe(u8, s);
            },
            else => {
                message.* = "pdf.font must be a string";
                return error.WrongType;
            },
        };
    }
    if (doc.root.get("audio")) |av| {
        const table = switch (av) {
            .table => |tb| tb,
            else => {
                message.* = "[audio] must be a table";
                return error.WrongType;
            },
        };
        errdefer cfg.deinit(gpa);
        if (table.get("recordings_dir")) |v| cfg.recordings_dir = try pathValue(gpa, v, "audio.recordings_dir", message);
        if (table.get("clips_dir")) |v| cfg.clips_dir = try pathValue(gpa, v, "audio.clips_dir", message);
        if (table.get("sample_rate")) |v| {
            const n = switch (v) {
                .integer => |i| i,
                else => {
                    message.* = "audio.sample_rate must be an integer";
                    return error.WrongType;
                },
            };
            cfg.sample_rate = for (sample_rates) |ok| {
                if (n == ok) break ok;
            } else {
                message.* = "audio.sample_rate must be 16000, 22050, 44100 or 48000";
                return error.OutOfRange;
            };
        }
        if (table.get("max_recording_seconds")) |v| {
            const n = switch (v) {
                .integer => |i| i,
                else => {
                    message.* = "audio.max_recording_seconds must be an integer";
                    return error.WrongType;
                },
            };
            if (n < 1 or n > 600) {
                message.* = "audio.max_recording_seconds must be 1 to 600";
                return error.OutOfRange;
            }
            cfg.max_recording_seconds = @intCast(n);
        }
    }
    return cfg;
}

fn pathValue(gpa: std.mem.Allocator, v: anytype, key: []const u8, message: *[]const u8) Error![]const u8 {
    _ = key;
    switch (v) {
        .string => |s| {
            if (s.len == 0) {
                message.* = "an [audio] path must not be empty";
                return error.EmptyPath;
            }
            return gpa.dupe(u8, s);
        },
        else => {
            message.* = "an [audio] path must be a string";
            return error.WrongType;
        },
    }
}

const t = std.testing;

test "empty config" {
    var buf: [128]u8 = undefined;
    var msg: []const u8 = "";
    const cfg = try parse(t.allocator, "", &buf, &msg);
    try t.expect(cfg.dataset_path == null);
}

test "dataset path and unknown keys" {
    var buf: [128]u8 = undefined;
    var msg: []const u8 = "";
    var cfg = try parse(t.allocator, "other = 1\n[dataset]\npath = \"/x/y.csv\"\n", &buf, &msg);
    defer cfg.deinit(t.allocator);
    try t.expectEqualStrings("/x/y.csv", cfg.dataset_path.?);
}

test "pdf font key" {
    var buf: [128]u8 = undefined;
    var msg: []const u8 = "";
    var cfg = try parse(t.allocator, "[pdf]\nfont = \"/f.ttf\"\n", &buf, &msg);
    defer cfg.deinit(t.allocator);
    try t.expectEqualStrings("/f.ttf", cfg.pdf_font_path.?);
    try t.expectError(error.WrongType, parse(t.allocator, "[pdf]\nfont = 1\n", &buf, &msg));
}

test "errors carry a message" {
    var buf: [128]u8 = undefined;
    var msg: []const u8 = "";
    try t.expectError(error.WrongType, parse(t.allocator, "[dataset]\npath = 3\n", &buf, &msg));
    try t.expectEqualStrings("dataset.path must be a string", msg);
    try t.expectError(error.WrongType, parse(t.allocator, "dataset = 1\n", &buf, &msg));
    try t.expectError(error.EmptyPath, parse(t.allocator, "[dataset]\npath = \"\"\n", &buf, &msg));
    try t.expectError(error.BadToml, parse(t.allocator, "[dataset\n", &buf, &msg));
    try t.expect(msg.len > 0);
}

test "audio section: values, defaults, and errors" {
    var buf: [128]u8 = undefined;
    var msg: []const u8 = "";
    var d = try parse(t.allocator, "", &buf, &msg);
    try t.expectEqual(@as(u32, 44100), d.sample_rate);
    try t.expectEqual(@as(u32, 120), d.max_recording_seconds);
    try t.expect(d.recordings_dir == null);
    d.deinit(t.allocator);

    var cfg = try parse(t.allocator, "[audio]\nrecordings_dir = \"/r\"\nclips_dir = \"/c\"\nsample_rate = 16000\nmax_recording_seconds = 30\n", &buf, &msg);
    defer cfg.deinit(t.allocator);
    try t.expectEqualStrings("/r", cfg.recordings_dir.?);
    try t.expectEqualStrings("/c", cfg.clips_dir.?);
    try t.expectEqual(@as(u32, 16000), cfg.sample_rate);
    try t.expectEqual(@as(u32, 30), cfg.max_recording_seconds);

    for (sample_rates) |rate| {
        var text_buf: [64]u8 = undefined;
        const text = try std.fmt.bufPrint(&text_buf, "[audio]\nsample_rate = {d}\n", .{rate});
        const c = try parse(t.allocator, text, &buf, &msg);
        try t.expectEqual(rate, c.sample_rate);
    }
    try t.expectError(error.OutOfRange, parse(t.allocator, "[audio]\nsample_rate = 12345\n", &buf, &msg));
    try t.expectError(error.OutOfRange, parse(t.allocator, "[audio]\nmax_recording_seconds = 0\n", &buf, &msg));
    try t.expectError(error.OutOfRange, parse(t.allocator, "[audio]\nmax_recording_seconds = 601\n", &buf, &msg));
    try t.expectError(error.WrongType, parse(t.allocator, "[audio]\nsample_rate = \"x\"\n", &buf, &msg));
    try t.expectError(error.WrongType, parse(t.allocator, "audio = 1\n", &buf, &msg));
    try t.expectError(error.EmptyPath, parse(t.allocator, "[audio]\nrecordings_dir = \"\"\n", &buf, &msg));
    try t.expectError(error.WrongType, parse(t.allocator, "[audio]\nclips_dir = 5\n", &buf, &msg));
}
