// SPDX-License-Identifier: GPL-2.0-or-later
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Headless core: no GTK, no OS UI dependencies (AGENT.md).
    const core = b.addModule("reio_core", .{
        .root_source_file = b.path("src/core/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    // Synthetic fixtures only (test/fixtures/synthetic/README.md).
    const fixtures = [_][]const u8{ "valid", "duplicate-codepoint", "bad-codepoint", "short-row", "bad-utf8", "quoted" };
    inline for (fixtures) |name| {
        core.addAnonymousImport("fixture-" ++ name, .{
            .root_source_file = b.path("test/fixtures/synthetic/" ++ name ++ ".csv"),
        });
    }

    const tests = b.addTest(.{ .root_module = core });
    const test_step = b.step("test", "Run headless core tests");
    test_step.dependOn(&b.addRunArtifact(tests).step);
}
