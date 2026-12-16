// SPDX-License-Identifier: GPL-2.0-or-later
//! reio-cli: command-line access to the glyph table (SPECS section 8). No GUI, no network.
//! `run` takes its streams and environment explicitly so tests can drive it headless.
//!
//! Syntax is EXPERIMENTAL (docs/manpages/reio-cli.1.md, COMPATIBILITY). JSON output carries
//! `schema_version` 1. Exit status: 0 ok, 1 invalid input or failure, 2 usage, 3 partial.

const std = @import("std");
const reio = @import("reio_core");
const config = @import("config");

const Io = std.Io;
const dataset = reio.dataset;
const query = reio.query;

pub const version = "0.0.0";
pub const schema_version = 1;

pub const exit_ok: u8 = 0;
pub const exit_fail: u8 = 1;
pub const exit_usage: u8 = 2;
pub const exit_partial: u8 = 3;

pub const help_text =
    \\Usage: reio-cli [-h | --help] [-V | --version]
    \\       reio-cli COMMAND [OPTIONS] [ARGUMENTS]
    \\
    \\Look up sounds of the RE_iO script from a glyph table. Experimental syntax.
    \\
    \\Commands:
    \\  validate               Check the glyph table; print its size and checksum.
    \\  list                   List sounds, optionally filtered, in table order.
    \\  show CODE              Show one sound by typing code (a111) or U+E000.
    \\  convert CODES...       Replace typing codes with glyphs; "-" reads stdin.
    \\
    \\Common options:
    \\  -d, --dataset FILE     Glyph table to read. Default: dataset.path in the
    \\                         reio-studio config file, else the bundled table.
    \\      --json             Write one line of JSON (schema_version 1).
    \\  -h, --help             Print help (also after a command) and exit 0.
    \\  -V, --version          Print the version and exit 0.
    \\  --                     End of options.
    \\
    \\Run "reio-cli COMMAND --help" for a command's options.
    \\
    \\Exit status: 0 success; 1 invalid input or failure; 2 usage error;
    \\3 partial result (convert: some codes unknown).
    \\
    \\See reio-cli(1).
    \\
;

const list_help =
    \\Usage: reio-cli list [OPTIONS]
    \\
    \\List sounds in table order, one per line:
    \\  CODEPOINT TAB TYPING-CODE TAB PLACE TAB MANNER TAB VOICING TAB attested|-
    \\Fields are not escaped; use --json for reliable parsing.
    \\
    \\Options (filters combine with AND; matching is exact except --search):
    \\      --place NAME       Only this place name (exact, case sensitive).
    \\      --manner NAME      Only this manner (exact).
    \\      --voicing LABEL    Only this upstream voicing label (exact).
    \\      --attested         Only sounds upstream marks attested.
    \\      --not-attested     Only sounds upstream does not mark attested.
    \\  -s, --search TEXT      Case-insensitive (ASCII) substring of place, manner,
    \\                         voicing, code, glyph id, place code or codepoint.
    \\  -d, --dataset FILE     Glyph table to read.
    \\      --json             JSON output.
    \\  -h, --help             Print this help.
    \\
    \\No match is not an error: the output is empty and the status is 0.
    \\
;

const show_help =
    \\Usage: reio-cli show [OPTIONS] CODE
    \\
    \\Show every field of one sound. CODE is a typing code (exact, case sensitive)
    \\or a codepoint written U+E000 (4 to 6 hex digits). A typing code is tried first.
    \\Bare hex without U+ is not accepted.
    \\
    \\Options: -d, --dataset FILE   --json   -h, --help
    \\
    \\Status 1 (message on standard error) if the code is not in the table.
    \\
;

const convert_help =
    \\Usage: reio-cli convert [OPTIONS] CODES...
    \\       reio-cli convert [OPTIONS] -
    \\
    \\Replace each whitespace-separated typing code with its glyph (a private-use
    \\character). Other text and whitespace are kept exactly. Arguments are joined
    \\with single spaces; "-" reads standard input (at most 1 MiB) instead.
    \\
    \\Options: -d, --dataset FILE   --json   -h, --help
    \\
    \\Unknown tokens stay as typed, are listed on standard error, and the status is 3.
    \\
;

const validate_help =
    \\Usage: reio-cli validate [OPTIONS]
    \\
    \\Check the glyph table (format: docs/data/schema.md). Prints the source, the
    \\number of sounds and attested sounds, and the SHA-256 of the file's bytes.
    \\Status 1 and a message on standard error if the table is invalid.
    \\
    \\Options: -d, --dataset FILE   --json   -h, --help
    \\
;

const Command = enum { validate, list, show, convert };

const Opts = struct {
    dataset_path: ?[]const u8 = null,
    json: bool = false,
    help: bool = false,
    place: ?[]const u8 = null,
    manner: ?[]const u8 = null,
    voicing: ?[]const u8 = null,
    attested: bool = false,
    not_attested: bool = false,
    search: ?[]const u8 = null,
};

fn usage(err: *Io.Writer, comptime fmt: []const u8, args: anytype) !u8 {
    try err.print("reio-cli: " ++ fmt ++ "\nTry 'reio-cli --help'.\n", args);
    return exit_usage;
}

/// Runs one invocation. `args` excludes the program name. Output is written to `out`/`err`;
/// the caller flushes them. Returns the exit status.
pub fn run(gpa: std.mem.Allocator, io: Io, env: *const std.process.Environ.Map, args: []const []const u8, out: *Io.Writer, err: *Io.Writer) !u8 {
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    if (args.len == 0) return usage(err, "missing command", .{});
    const first = args[0];
    if (std.mem.eql(u8, first, "-h") or std.mem.eql(u8, first, "--help")) {
        try out.writeAll(help_text);
        return exit_ok;
    }
    if (std.mem.eql(u8, first, "-V") or std.mem.eql(u8, first, "--version")) {
        try out.writeAll("reio-cli " ++ version ++ "\n");
        return exit_ok;
    }
    const cmd = std.meta.stringToEnum(Command, first) orelse
        return usage(err, "unknown command '{s}'", .{first});

    // ---- option parsing for the command ----
    var o: Opts = .{};
    var operands: std.ArrayList([]const u8) = .empty;
    var i: usize = 1;
    var only_operands = false;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (only_operands or a.len == 0 or a[0] != '-' or std.mem.eql(u8, a, "-")) {
            try operands.append(arena, a);
            continue;
        }
        if (std.mem.eql(u8, a, "--")) {
            only_operands = true;
            continue;
        }
        var name = a;
        var inline_val: ?[]const u8 = null;
        if (std.mem.startsWith(u8, a, "--")) {
            if (std.mem.indexOfScalar(u8, a, '=')) |eq| {
                name = a[0..eq];
                inline_val = a[eq + 1 ..];
            }
        }
        const takes_value = inline_val != null or isValueOpt(name);
        if (std.mem.eql(u8, name, "-h") or std.mem.eql(u8, name, "--help")) {
            o.help = true;
        } else if (std.mem.eql(u8, name, "--json")) {
            if (inline_val != null) return usage(err, "option --json takes no value", .{});
            o.json = true;
        } else if (std.mem.eql(u8, name, "--attested")) {
            o.attested = true;
        } else if (std.mem.eql(u8, name, "--not-attested")) {
            o.not_attested = true;
        } else if (isValueOpt(name)) {
            const v = inline_val orelse blk: {
                i += 1;
                if (i >= args.len) return usage(err, "option {s} needs a value", .{name});
                break :blk args[i];
            };
            if (std.mem.eql(u8, name, "-d") or std.mem.eql(u8, name, "--dataset")) o.dataset_path = v //
            else if (std.mem.eql(u8, name, "--place")) o.place = v //
            else if (std.mem.eql(u8, name, "--manner")) o.manner = v //
            else if (std.mem.eql(u8, name, "--voicing")) o.voicing = v //
            else o.search = v;
        } else {
            _ = takes_value;
            return usage(err, "unknown option '{s}'", .{name});
        }
    }

    // Options that belong to `list` only.
    const list_only = o.place != null or o.manner != null or o.voicing != null or o.attested or o.not_attested or o.search != null;
    if (o.help) {
        try out.writeAll(switch (cmd) {
            .validate => validate_help,
            .list => list_help,
            .show => show_help,
            .convert => convert_help,
        });
        return exit_ok;
    }
    if (list_only and cmd != .list) return usage(err, "filter options are only valid for 'list'", .{});
    if (o.attested and o.not_attested) return usage(err, "--attested and --not-attested cannot be combined", .{});
    switch (cmd) {
        .validate, .list => if (operands.items.len != 0) return usage(err, "'{s}' takes no arguments", .{first}),
        .show => if (operands.items.len != 1) return usage(err, "'show' needs exactly one CODE", .{}),
        .convert => if (operands.items.len == 0) return usage(err, "'convert' needs at least one code, or '-'", .{}),
    }

    // ---- dataset ----
    var source: []const u8 = "bundled";
    var bytes: []const u8 = @embedFile("bundled-csv");
    var path: ?[]const u8 = o.dataset_path;
    if (path == null) {
        if (configPath(arena, env)) |cp| {
            if (Io.Dir.cwd().readFileAlloc(io, cp, arena, .limited(1 << 20))) |text| {
                var mbuf: [256]u8 = undefined;
                var msg: []const u8 = "";
                const cfg = config.parse(arena, text, &mbuf, &msg) catch |e| {
                    try err.print("reio-cli: config {s}: {t}: {s}\n", .{ cp, e, msg });
                    return exit_fail;
                };
                path = cfg.dataset_path;
            } else |e| if (e != error.FileNotFound) {
                try err.print("reio-cli: cannot read config {s}: {t}\n", .{ cp, e });
                return exit_fail;
            }
        }
    }
    if (path) |p| {
        bytes = Io.Dir.cwd().readFileAlloc(io, p, arena, .limited(dataset.max_input_bytes)) catch |e| {
            try err.print("reio-cli: cannot read {s}: {t}\n", .{ p, e });
            return exit_fail;
        };
        source = p;
    }
    var diag: dataset.Diagnostic = .{};
    var ds = dataset.parse(gpa, bytes, &diag) catch |e| {
        if (e == error.OutOfMemory) return e;
        try err.print("reio-cli: {s} rejected ({t}): record {d}, field '{s}': {s}\n", .{ source, e, diag.record, diag.field, diag.message });
        return exit_fail;
    };
    defer ds.deinit();

    return switch (cmd) {
        .validate => cmdValidate(arena, &ds, source, o, out),
        .list => cmdList(arena, gpa, &ds, source, o, out),
        .show => cmdShow(arena, &ds, operands.items[0], o, out, err),
        .convert => cmdConvert(gpa, arena, io, &ds, operands.items, o, out, err),
    };
}

fn isValueOpt(n: []const u8) bool {
    inline for (.{ "-d", "--dataset", "--place", "--manner", "--voicing", "-s", "--search" }) |v| {
        if (std.mem.eql(u8, n, v)) return true;
    }
    return false;
}

fn configPath(arena: std.mem.Allocator, env: *const std.process.Environ.Map) ?[]const u8 {
    if (env.get("XDG_CONFIG_HOME")) |x| if (x.len > 0 and x[0] == '/')
        return std.fmt.allocPrint(arena, "{s}/reio-studio/config.toml", .{x}) catch null;
    if (env.get("HOME")) |h| if (h.len > 0)
        return std.fmt.allocPrint(arena, "{s}/.config/reio-studio/config.toml", .{h}) catch null;
    return null;
}

fn writeJson(arena: std.mem.Allocator, out: *Io.Writer, value: anytype) !void {
    const s = try std.json.Stringify.valueAlloc(arena, value, .{});
    try out.writeAll(s);
    try out.writeByte('\n');
}

fn cpText(arena: std.mem.Allocator, cp: u21) ![]const u8 {
    return std.fmt.allocPrint(arena, "U+{X:0>4}", .{cp});
}

fn cmdValidate(arena: std.mem.Allocator, ds: *const dataset.Dataset, source: []const u8, o: Opts, out: *Io.Writer) !u8 {
    var att: usize = 0;
    for (ds.sounds) |s| att += @intFromBool(s.attested);
    const hex = std.fmt.bytesToHex(ds.checksum, .lower);
    if (o.json) {
        try writeJson(arena, out, .{
            .schema_version = schema_version,
            .command = "validate",
            .ok = true,
            .source = source,
            .sounds = ds.sounds.len,
            .attested = att,
            .sha256 = &hex,
        });
    } else {
        try out.print("OK: {s}\nsounds: {d}\nattested (upstream assertion): {d}\nsha256: {s}\n", .{ source, ds.sounds.len, att, &hex });
    }
    return exit_ok;
}

const JsonSound = struct {
    codepoint: []const u8,
    typing_code: []const u8,
    glyph_id: []const u8,
    place_name: []const u8,
    place_family: []const u8,
    manner: []const u8,
    voicing: []const u8,
    attested: bool,
};

fn brief(arena: std.mem.Allocator, s: dataset.Sound) !JsonSound {
    return .{
        .codepoint = try cpText(arena, s.codepoint),
        .typing_code = s.typing_code,
        .glyph_id = s.glyph_id,
        .place_name = s.place_name,
        .place_family = s.place_family,
        .manner = s.manner,
        .voicing = s.voicing,
        .attested = s.attested,
    };
}

fn cmdList(arena: std.mem.Allocator, gpa: std.mem.Allocator, ds: *const dataset.Dataset, source: []const u8, o: Opts, out: *Io.Writer) !u8 {
    const f: query.Filter = .{
        .text = o.search orelse "",
        .attested = if (o.attested) .attested else if (o.not_attested) .not_attested else .all,
        .place = o.place,
        .manner = o.manner,
        .voicing = o.voicing,
    };
    const idx = try query.search(gpa, ds, f);
    defer gpa.free(idx);
    if (o.json) {
        const items = try arena.alloc(JsonSound, idx.len);
        for (idx, items) |i, *it| it.* = try brief(arena, ds.sounds[i]);
        try writeJson(arena, out, .{ .schema_version = schema_version, .command = "list", .source = source, .count = idx.len, .sounds = items });
    } else {
        for (idx) |i| {
            const s = ds.sounds[i];
            try out.print("U+{X:0>4}\t{s}\t{s}\t{s}\t{s}\t{s}\n", .{ s.codepoint, s.typing_code, s.place_name, s.manner, s.voicing, if (s.attested) "attested" else "-" });
        }
    }
    return exit_ok;
}

fn findSound(ds: *const dataset.Dataset, code: []const u8) ?dataset.Sound {
    for (ds.sounds) |s| if (std.mem.eql(u8, s.typing_code, code)) return s;
    if (code.len >= 6 and code.len <= 8 and (std.mem.startsWith(u8, code, "U+") or std.mem.startsWith(u8, code, "u+"))) {
        const v = std.fmt.parseInt(u32, code[2..], 16) catch return null;
        if (v > 0x10FFFF) return null;
        if (ds.findCodepoint(@intCast(v))) |i| return ds.sounds[i];
    }
    return null;
}

fn cmdShow(arena: std.mem.Allocator, ds: *const dataset.Dataset, code: []const u8, o: Opts, out: *Io.Writer, err: *Io.Writer) !u8 {
    const s = findSound(ds, code) orelse {
        try err.print("reio-cli: no sound with typing code or codepoint '{s}'\n", .{code});
        return exit_fail;
    };
    const cp = try cpText(arena, s.codepoint);
    if (o.json) {
        try writeJson(arena, out, .{
            .schema_version = schema_version,
            .command = "show",
            .sound = .{
                .codepoint = cp,
                .typing_code = s.typing_code,
                .glyph_id = s.glyph_id,
                .place_code = s.place_code,
                .place_name = s.place_name,
                .place_family = s.place_family,
                .manner = s.manner,
                .manner_code = s.manner_code,
                .voicing = s.voicing,
                .attested = s.attested,
                .has_ink = s.has_ink,
                .row = s.row,
                .col = s.col,
                .row_group = s.row_group,
                .row_in_group = s.row_in_group,
                .col_group = s.col_group,
                .col_in_group = s.col_in_group,
            },
        });
    } else {
        try out.print(
            \\codepoint: {s}
            \\typing_code: {s}
            \\glyph_id: {s}
            \\place_code: {s}
            \\place_name: {s}
            \\place_family: {s}
            \\manner: {s}
            \\manner_code: {s}
            \\voicing: {s} (upstream label, unconfirmed)
            \\attested: {s} (upstream assertion, not verified)
            \\has_ink: {s}
            \\chart_position: row {d}, col {d}, row_group {d}, row_in_group {d}, col_group {d}, col_in_group {d}
            \\
        , .{
            cp,                              s.typing_code,                   s.glyph_id,    s.place_code,   s.place_name, s.place_family,
            s.manner,                        s.manner_code,                   s.voicing,     if (s.attested) "yes" else "no",
            if (s.has_ink) "yes" else "no", s.row,   s.col, s.row_group, s.row_in_group, s.col_group, s.col_in_group,
        });
    }
    return exit_ok;
}

fn cmdConvert(gpa: std.mem.Allocator, arena: std.mem.Allocator, io: Io, ds: *const dataset.Dataset, operands: []const []const u8, o: Opts, out: *Io.Writer, err: *Io.Writer) !u8 {
    var input: []const u8 = undefined;
    if (operands.len == 1 and std.mem.eql(u8, operands[0], "-")) {
        var rbuf: [4096]u8 = undefined;
        var fr = Io.File.stdin().reader(io, &rbuf);
        input = fr.interface.allocRemaining(arena, .limited(1 << 20)) catch |e| {
            try err.print("reio-cli: cannot read standard input: {t}\n", .{e});
            return exit_fail;
        };
        input = std.mem.trimEnd(u8, input, "\r\n");
        if (!std.unicode.utf8ValidateSlice(input)) {
            try err.writeAll("reio-cli: standard input is not valid UTF-8\n");
            return exit_fail;
        }
    } else {
        input = try std.mem.join(arena, " ", operands);
    }
    const conv = try reio.transcript.convertTypingCodes(gpa, ds, input);
    defer conv.deinit(gpa);
    if (o.json) {
        try writeJson(arena, out, .{
            .schema_version = schema_version,
            .command = "convert",
            .text = conv.text,
            .unresolved = conv.unresolved,
            .complete = conv.unresolved.len == 0,
        });
    } else {
        try out.writeAll(conv.text);
        try out.writeByte('\n');
    }
    if (conv.unresolved.len > 0) {
        try err.writeAll("reio-cli: unknown typing code(s):");
        for (conv.unresolved) |tok| try err.print(" {s}", .{tok});
        try err.writeAll("\n");
        return exit_partial;
    }
    return exit_ok;
}

// ---- tests (synthetic fixtures only) ----

const t = std.testing;

const Fixture = struct {
    tmp: t.TmpDir,
    path: []u8,

    fn init(contents: []const u8) !Fixture {
        var tmp = t.tmpDir(.{});
        errdefer tmp.cleanup();
        try tmp.dir.writeFile(t.io, .{ .sub_path = "t.csv", .data = contents });
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        const dir = try tmp.dir.realPath(t.io, &buf);
        const path = try std.fmt.allocPrint(t.allocator, "{s}/t.csv", .{dir});
        return .{ .tmp = tmp, .path = path };
    }

    fn deinit(self: *Fixture) void {
        t.allocator.free(self.path);
        self.tmp.cleanup();
    }
};

const Run = struct { status: u8, out: []u8, err: []u8 };

fn exec(args: []const []const u8) !Run {
    var env: std.process.Environ.Map = .init(t.allocator);
    defer env.deinit();
    var out: Io.Writer.Allocating = .init(t.allocator);
    errdefer out.deinit();
    var er: Io.Writer.Allocating = .init(t.allocator);
    errdefer er.deinit();
    const st = try run(t.allocator, t.io, &env, args, &out.writer, &er.writer);
    return .{ .status = st, .out = try out.toOwnedSlice(), .err = try er.toOwnedSlice() };
}

fn free(r: Run) void {
    t.allocator.free(r.out);
    t.allocator.free(r.err);
}

test "help and version succeed and write only stdout" {
    for ([_][]const []const u8{ &.{"--help"}, &.{"-h"}, &.{"list", "--help"}, &.{"show", "-h"}, &.{"convert", "--help"}, &.{"validate", "-h"} }) |a| {
        const r = try exec(a);
        defer free(r);
        try t.expectEqual(exit_ok, r.status);
        try t.expect(std.mem.startsWith(u8, r.out, "Usage: reio-cli"));
        try t.expectEqual(@as(usize, 0), r.err.len);
    }
    const v = try exec(&.{"--version"});
    defer free(v);
    try t.expectEqualStrings("reio-cli 0.0.0\n", v.out);
}

test "usage errors exit 2 with a stderr message and empty stdout" {
    for ([_][]const []const u8{ &.{}, &.{"bogus"}, &.{ "list", "--nope" }, &.{ "show" }, &.{ "show", "a", "b" }, &.{ "convert" }, &.{ "list", "extra" }, &.{ "validate", "--place", "x" }, &.{ "list", "--attested", "--not-attested" }, &.{ "list", "--place" } }) |a| {
        const r = try exec(a);
        defer free(r);
        try t.expectEqual(exit_usage, r.status);
        try t.expectEqual(@as(usize, 0), r.out.len);
        try t.expect(std.mem.startsWith(u8, r.err, "reio-cli: "));
    }
}

test "validate on the bundled table (no -d)" {
    const r = try exec(&.{ "validate", "--json" });
    defer free(r);
    try t.expectEqual(exit_ok, r.status);
    try t.expect(std.mem.indexOf(u8, r.out, "\"sounds\":2268") != null);
    try t.expect(std.mem.indexOf(u8, r.out, "\"attested\":566") != null);
    try t.expect(std.mem.indexOf(u8, r.out, "\"schema_version\":1") != null);
}

test "invalid dataset exits 1 and names the record" {
    var fx = try Fixture.init(@embedFile("fixture-duplicate-codepoint"));
    defer fx.deinit();
    const r = try exec(&.{ "validate", "-d", fx.path });
    defer free(r);
    try t.expectEqual(exit_fail, r.status);
    try t.expectEqual(@as(usize, 0), r.out.len);
    try t.expect(std.mem.indexOf(u8, r.err, "duplicate codepoint") != null);
    const m = try exec(&.{ "validate", "--dataset", "/nonexistent/x.csv" });
    defer free(m);
    try t.expectEqual(exit_fail, m.status);
    try t.expect(std.mem.indexOf(u8, m.err, "cannot read") != null);
}

test "list, show and convert on the synthetic fixture" {
    var fx = try Fixture.init(@embedFile("fixture-valid"));
    defer fx.deinit();

    const all = try exec(&.{ "list", "-d", fx.path });
    defer free(all);
    try t.expectEqual(exit_ok, all.status);
    try t.expectEqual(@as(usize, 4), std.mem.count(u8, all.out, "\n"));
    try t.expect(std.mem.startsWith(u8, all.out, "U+F0000\ts111\t"));

    const none = try exec(&.{ "list", "-d", fx.path, "--place=no-such-place", "--json" });
    defer free(none);
    try t.expectEqual(exit_ok, none.status);
    try t.expect(std.mem.indexOf(u8, none.out, "\"count\":0") != null);

    const one = try exec(&.{ "show", "-d", fx.path, "s111" });
    defer free(one);
    try t.expectEqual(exit_ok, one.status);
    try t.expect(std.mem.indexOf(u8, one.out, "codepoint: U+F0000") != null);
    const by_cp = try exec(&.{ "show", "-d", fx.path, "U+F0001", "--json" });
    defer free(by_cp);
    try t.expect(std.mem.indexOf(u8, by_cp.out, "\"typing_code\":\"s211\"") != null);
    const miss = try exec(&.{ "show", "-d", fx.path, "zzz" });
    defer free(miss);
    try t.expectEqual(exit_fail, miss.status);

    const ok = try exec(&.{ "convert", "-d", fx.path, "s111", "s211" });
    defer free(ok);
    try t.expectEqual(exit_ok, ok.status);
    try t.expectEqualStrings("\u{F0000} \u{F0001}\n", ok.out);

    const part = try exec(&.{ "convert", "-d", fx.path, "--json", "s111 nope" });
    defer free(part);
    try t.expectEqual(exit_partial, part.status);
    try t.expect(std.mem.indexOf(u8, part.out, "\"complete\":false") != null);
    try t.expect(std.mem.indexOf(u8, part.err, "nope") != null);
}

test "options: -- ends option parsing and the filters work on the bundled table" {
    const r = try exec(&.{ "convert", "--", "-x" });
    defer free(r);
    try t.expectEqual(exit_partial, r.status); // "-x" is an operand, an unknown code
    const f = try exec(&.{ "list", "--attested", "--manner", "Stop", "--json" });
    defer free(f);
    try t.expectEqual(exit_ok, f.status);
    try t.expect(std.mem.indexOf(u8, f.out, "\"command\":\"list\"") != null);
}
