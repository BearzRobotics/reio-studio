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

    pub fn deinit(self: *Config, gpa: std.mem.Allocator) void {
        if (self.dataset_path) |p| gpa.free(p);
        if (self.pdf_font_path) |p| gpa.free(p);
        self.* = .{};
    }
};

pub const Error = error{ BadToml, WrongType, EmptyPath, OutOfMemory };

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
    return cfg;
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
