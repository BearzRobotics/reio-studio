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

    // Documentation examples (verified by tests; docs quote these files).
    inline for (.{ "dictionary-example", "transcript-example", "clips-example" }) |name| {
        core.addAnonymousImport("doc-" ++ name, .{
            .root_source_file = b.path("test/fixtures/synthetic/" ++ name ++ ".json"),
        });
    }

    // GUI: same GObject bindings as DKDE (docs/decisions/2026-12-14-gtk-bindings.md).
    const gobject = b.dependency("gobject", .{ .target = target, .optimize = optimize });
    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/ui/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "reio_core", .module = core }},
    });
    exe_mod.linkSystemLibrary("gtk4", .{});
    inline for (.{ "glib2", "gobject2", "gio2", "gtk4", "gdk4", "pango1" }) |name| {
        exe_mod.addImport(name, gobject.module(name));
    }
    const exe = b.addExecutable(.{ .name = "reio-studio", .root_module = exe_mod });
    // No console window behind the GUI on Windows (help and version attach to the caller's console).
    if (target.result.os.tag == .windows) {
        exe.subsystem = .windows;
        // The program's icon in Explorer, the taskbar and the title bar.
        exe.root_module.addWin32ResourceFile(.{ .file = b.path("data/icons/reio-studio.rc") });
    }
    b.installArtifact(exe);

    const toml = b.dependency("toml", .{ .target = target, .optimize = optimize }).module("toml");
    const config_mod = b.createModule(.{
        .root_source_file = b.path("src/app/config.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "toml", .module = toml }},
    });
    exe_mod.addImport("config", config_mod);
    const files_mod = b.createModule(.{
        .root_source_file = b.path("src/app/files.zig"),
        .target = target,
        .optimize = optimize,
    });
    exe_mod.addImport("files", files_mod);
    const paths_mod = b.createModule(.{
        .root_source_file = b.path("src/app/paths.zig"),
        .target = target,
        .optimize = optimize,
    });
    exe_mod.addImport("paths", paths_mod);
    // Translations (GNU .mo catalogs, modelled on DKDE): docs/translating.md.
    const i18n_mod = b.createModule(.{
        .root_source_file = b.path("src/app/i18n.zig"),
        .target = target,
        .optimize = optimize,
    });
    exe_mod.addImport("i18n", i18n_mod);
    const i18n_tests = b.addTest(.{ .root_module = i18n_mod });
    const paths_tests = b.addTest(.{ .root_module = paths_mod });
    const files_tests = b.addTest(.{ .root_module = files_mod });
    const config_tests = b.addTest(.{ .root_module = config_mod });

    // Bundled script data (data/reio-script/PROVENANCE.md): the default dataset and font.
    const bundled = [_]struct { []const u8, []const u8 }{
        .{ "bundled-csv", "data/reio-script/REiO-Script-glyphs.csv" },
        .{ "bundled-font", "data/reio-script/REiO-Script.ttf" },
    };
    inline for (bundled) |item| {
        exe_mod.addAnonymousImport(item[0], .{ .root_source_file = b.path(item[1]) });
    }
    core.addAnonymousImport("bundled-csv", .{ .root_source_file = b.path(bundled[0][1]) });
    // fontconfig registers the bundled font for this process on every platform (on Windows too:
    // GTK is told to use its fontconfig text backend there, see registerBundledFont).
    exe_mod.linkSystemLibrary("fontconfig", .{});

    // reio-cli (SPECS 8): headless command-line tool over the core; no GTK.
    const cli_mod = b.createModule(.{
        .root_source_file = b.path("src/cli/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "reio_core", .module = core },
            .{ .name = "config", .module = config_mod },
            .{ .name = "paths", .module = paths_mod },
        },
    });
    cli_mod.addAnonymousImport("bundled-csv", .{ .root_source_file = b.path(bundled[0][1]) });
    inline for (.{ "valid", "duplicate-codepoint" }) |name| {
        cli_mod.addAnonymousImport("fixture-" ++ name, .{ .root_source_file = b.path("test/fixtures/synthetic/" ++ name ++ ".csv") });
    }
    const cli_exe = b.addExecutable(.{ .name = "reio-cli", .root_module = cli_mod });
    b.installArtifact(cli_exe);
    // Files installed beside the programs (Linux and other Unix; the Windows zip is assembled by
    // tools/windows/package.py). docs/build.md, "Installation".
    if (target.result.os.tag != .windows) installSupportFiles(b);

    // `zig build cli` builds only the command-line tool: no GTK needed (useful for other targets).
    const cli_step = b.step("cli", "Build only reio-cli (no GTK)");
    cli_step.dependOn(&b.addInstallArtifact(cli_exe, .{}).step);
    const cli_tests = b.addTest(.{ .root_module = cli_mod });

    // PDF export (pdf-zig). Embeds the bundled RE_iO font; tests use the bundled font too.
    const pdf_dep = b.dependency("pdf", .{ .target = target, .optimize = optimize });
    const pdf_export_mod = b.createModule(.{
        .root_source_file = b.path("src/app/pdf_export.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "pdf", .module = pdf_dep.module("pdf") },
            .{ .name = "reio_core", .module = core },
        },
    });
    pdf_export_mod.addAnonymousImport("bundled-font", .{ .root_source_file = b.path("data/reio-script/REiO-Script.ttf") });
    exe_mod.addImport("pdf_export", pdf_export_mod);
    const pdf_export_tests = b.addTest(.{ .root_module = pdf_export_mod });

    // Audio (SPECS 7.5): miniaudio via a small C wrapper (third_party/miniaudio/PROVENANCE.md).
    const audio_mod = b.createModule(.{
        .root_source_file = b.path("src/app/audio.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    audio_mod.addIncludePath(b.path("third_party/miniaudio"));
    audio_mod.addIncludePath(b.path("third_party/audio"));
    audio_mod.addCSourceFiles(.{
        .files = &.{ "third_party/audio/ra.c", "third_party/miniaudio/miniaudio.c" },
        .flags = &.{"-std=c99"},
    });
    exe_mod.addImport("audio", audio_mod);
    const audio_tests = b.addTest(.{ .root_module = audio_mod });
    const recordings_mod = b.createModule(.{
        .root_source_file = b.path("src/app/recordings.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "reio_core", .module = core }},
    });
    recordings_mod.addImport("files", files_mod);
    exe_mod.addImport("recordings", recordings_mod);
    const recordings_tests = b.addTest(.{ .root_module = recordings_mod });

    const tests = b.addTest(.{ .root_module = core });
    const test_step = b.step("test", "Run headless core tests");
    test_step.dependOn(&b.addRunArtifact(tests).step);
    test_step.dependOn(&b.addRunArtifact(config_tests).step);
    test_step.dependOn(&b.addRunArtifact(files_tests).step);
    test_step.dependOn(&b.addRunArtifact(cli_tests).step);
    test_step.dependOn(&b.addRunArtifact(paths_tests).step);
    test_step.dependOn(&b.addRunArtifact(i18n_tests).step);
    test_step.dependOn(&b.addRunArtifact(pdf_export_tests).step);
    test_step.dependOn(&b.addRunArtifact(audio_tests).step);
    test_step.dependOn(&b.addRunArtifact(recordings_tests).step);
}

const app_id = "io.github.BearzRobotics.ReioStudio";

/// The manual sources in docs/manpages, as (name, section).
const manual_pages = [_]struct { []const u8, u8 }{
    .{ "reio-studio", 1 },
    .{ "reio-cli", 1 },
    .{ "reio-studio-config", 5 },
    .{ "reio-clips", 5 },
    .{ "reio-dictionary", 5 },
    .{ "reio-transcript", 5 },
    .{ "reio-studio", 7 },
};

/// Manual pages are installed in three forms (docs/build.md, "Installation"):
///  - always: the Markdown sources under `share/reio-studio/help/` (as DKDE does) and inside the
///    documentation tree; plain man(1) never sees them, so no distribution is affected;
///  - `-Dman-markdown=true`: also `share/man/manN/NAME.N.md`, where DKDE's `dkman` finds them (a
///    FenrirOS package turns this on; man-db prints warnings about .md files in its directories);
///  - `-Dman-roff=true`: also real roff man(7) pages in `share/man/manN/`, converted by
///    tools/man/md2man.py (needs python3 only for this option).
fn installSupportFiles(b: *std.Build) void {
    b.installFile("data/desktop/" ++ app_id ++ ".desktop", "share/applications/" ++ app_id ++ ".desktop");
    b.installFile("data/desktop/" ++ app_id ++ ".metainfo.xml", "share/metainfo/" ++ app_id ++ ".metainfo.xml");
    b.installDirectory(.{ .source_dir = b.path("data/icons/hicolor"), .install_dir = .prefix, .install_subdir = "share/icons/hicolor" });
    // Compiled translation catalogs (tools/i18n.py compile); the program looks in share/reio-studio/locale.
    b.installDirectory(.{ .source_dir = b.path("data/locale"), .install_dir = .prefix, .install_subdir = "share/reio-studio/locale" });
    // Offline help: the whole documentation tree.
    b.installDirectory(.{ .source_dir = b.path("docs"), .install_dir = .prefix, .install_subdir = "share/doc/reio-studio" });

    const markdown = b.option(bool, "man-markdown", "Also install the Markdown manual pages into share/man/manN/ for dkman (default: off)") orelse false;
    const roff = b.option(bool, "man-roff", "Also install the manual pages as roff man(7) files (needs python3 to convert them; default: off)") orelse false;
    inline for (manual_pages) |page| {
        const name = page[0];
        const section = std.fmt.comptimePrint("{d}", .{page[1]});
        const file = name ++ "." ++ section;
        b.installFile("docs/manpages/" ++ file ++ ".md", "share/reio-studio/help/" ++ file ++ ".md");
        if (markdown) b.installFile("docs/manpages/" ++ file ++ ".md", "share/man/man" ++ section ++ "/" ++ file ++ ".md");
        if (roff) {
            const run = b.addSystemCommand(&.{ "python3", "-I" });
            run.addFileArg(b.path("tools/man/md2man.py"));
            run.addFileArg(b.path("docs/manpages/" ++ file ++ ".md"));
            const out = run.addOutputFileArg(file);
            run.addArg(@import("build.zig.zon").version);
            b.getInstallStep().dependOn(&b.addInstallFileWithDir(out, .prefix, "share/man/man" ++ section ++ "/" ++ file).step);
        }
    }
}
