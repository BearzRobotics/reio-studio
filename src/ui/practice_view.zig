// SPDX-License-Identifier: GPL-2.0-or-later
//! The Practice tab (SPECS 7.5, text-only exercises). Questions come from `core.practice`,
//! generated from the loaded glyph table. Wrong answers can be retried; "Show answer" reveals
//! the answer with its explanation. The tab keeps simple counts for the session (questions
//! solved at the first try out of questions shown) and does no pronunciation scoring: it never
//! listens to anything. All GTK calls run on the main thread. The dataset is borrowed.

const std = @import("std");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const reio = @import("reio_core");
const Browser = @import("browser.zig").Browser;
const i18n = @import("i18n");
const tr = i18n.tr;
const practice = reio.practice;

const font_family = "RE_iO Script";
const max_options = 4;

const OptCtx = struct { view: *PracticeView, index: usize };

pub const PracticeView = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    browser: *Browser,

    gen: practice.Generator = undefined,
    kind: practice.Kind = .identify,
    q: ?practice.Question = null,
    attempts: u32 = 0,
    solved: bool = false,
    shown_count: u32 = 0,
    first_try: u32 = 0,

    prompt: *gtk.Label = undefined,
    glyph: *gtk.Label = undefined,
    opt_box: *gtk.Box = undefined,
    opt_btns: [max_options]*gtk.Button = undefined,
    opt_ctx: [max_options]OptCtx = undefined,
    type_box: *gtk.Box = undefined,
    entry: *gtk.Entry = undefined,
    feedback: *gtk.Label = undefined,
    counts: *gtk.Label = undefined,
    attested_only: *gtk.CheckButton = undefined,

    pub fn build(self: *PracticeView) *gtk.Box {
        var seed_bytes: [8]u8 = undefined;
        self.io.random(&seed_bytes);
        self.gen = practice.Generator.init(self.gpa, self.browser.ds, std.mem.readInt(u64, &seed_bytes, .little), .{});

        const root = gtk.Box.new(.vertical, 8);
        const rw = root.as(gtk.Widget);
        rw.setMarginTop(6);
        rw.setMarginBottom(6);
        rw.setMarginStart(6);
        rw.setMarginEnd(6);

        const note = gtk.Label.new(tr("Practice checks your recall of the loaded table's labels (place, manner, voicing, glyph, typing code). The table is an unreviewed upstream draft, so this is not a test of reviewed phonetics. There is no audio and no pronunciation scoring.").ptr);
        note.setXalign(0);
        note.setWrap(1);
        root.append(note.as(gtk.Widget));

        const bar = gtk.Box.new(.horizontal, 6);
        bar.append(gtk.Label.new(tr("Exercise:").ptr).as(gtk.Widget));
        const names = [_]?[*:0]const u8{ tr("Identify the glyph").ptr, tr("Compare two sounds").ptr, tr("Type the typing code").ptr, null };
        const dd = gtk.DropDown.newFromStrings(@ptrCast(&names));
        _ = gobject.Object.signals.notify.connect(dd, *PracticeView, &onKind, self, .{ .detail = "selected" });
        bar.append(dd.as(gtk.Widget));
        self.attested_only = gtk.CheckButton.newWithLabel(tr("Attested sounds only (upstream's flag)").ptr);
        bar.append(self.attested_only.as(gtk.Widget));
        const nb = gtk.Button.newWithLabel(tr("New question").ptr);
        _ = gtk.Button.signals.clicked.connect(nb, *PracticeView, &onNew, self, .{});
        bar.append(nb.as(gtk.Widget));
        root.append(bar.as(gtk.Widget));

        self.prompt = gtk.Label.new("");
        self.prompt.setXalign(0);
        self.prompt.setWrap(1);
        self.prompt.setSelectable(1);
        root.append(self.prompt.as(gtk.Widget));

        self.glyph = gtk.Label.new("");
        self.glyph.setXalign(0);
        root.append(self.glyph.as(gtk.Widget));

        self.opt_box = gtk.Box.new(.horizontal, 8);
        for (&self.opt_btns, &self.opt_ctx, 0..) |*b, *c, i| {
            c.* = .{ .view = self, .index = i };
            b.* = gtk.Button.new();
            _ = gtk.Button.signals.clicked.connect(b.*, *OptCtx, &onOption, c, .{});
            self.opt_box.append(b.*.as(gtk.Widget));
        }
        root.append(self.opt_box.as(gtk.Widget));

        self.type_box = gtk.Box.new(.horizontal, 6);
        self.entry = gtk.Entry.new();
        self.entry.setPlaceholderText(tr("typing code, e.g. a111").ptr);
        self.entry.as(gtk.Widget).setHexpand(1);
        _ = gtk.Entry.signals.activate.connect(self.entry, *PracticeView, &onActivate, self, .{});
        self.type_box.append(self.entry.as(gtk.Widget));
        const cb = gtk.Button.newWithLabel(tr("Check").ptr);
        _ = gtk.Button.signals.clicked.connect(cb, *PracticeView, &onCheck, self, .{});
        self.type_box.append(cb.as(gtk.Widget));
        root.append(self.type_box.as(gtk.Widget));

        const row = gtk.Box.new(.horizontal, 6);
        const sb = gtk.Button.newWithLabel(tr("Show answer").ptr);
        _ = gtk.Button.signals.clicked.connect(sb, *PracticeView, &onShow, self, .{});
        row.append(sb.as(gtk.Widget));
        root.append(row.as(gtk.Widget));

        self.feedback = gtk.Label.new(tr("Press New question to start.").ptr);
        self.feedback.setXalign(0);
        self.feedback.setWrap(1);
        self.feedback.setSelectable(1);
        root.append(self.feedback.as(gtk.Widget));
        self.counts = gtk.Label.new("");
        self.counts.setXalign(0);
        root.append(self.counts.as(gtk.Widget));

        self.opt_box.as(gtk.Widget).setVisible(0);
        self.type_box.as(gtk.Widget).setVisible(0);
        self.updateCounts();
        return root;
    }

    pub fn deinit(self: *PracticeView) void {
        if (self.q) |*q| q.deinit();
    }

    fn onKind(dd: *gtk.DropDown, _: *gobject.ParamSpec, self: *PracticeView) callconv(.c) void {
        self.kind = switch (dd.getSelected()) {
            1 => .compare,
            2 => .construct,
            else => .identify,
        };
        self.newQuestion();
    }

    fn onNew(_: *gtk.Button, self: *PracticeView) callconv(.c) void {
        self.newQuestion();
    }

    fn newQuestion(self: *PracticeView) void {
        self.gen.settings.attested_only = self.attested_only.getActive() != 0;
        if (self.q) |*old| old.deinit();
        self.q = null;
        const q = self.gen.next(self.kind) catch |e| {
            self.prompt.setText("");
            self.glyph.setText("");
            self.opt_box.as(gtk.Widget).setVisible(0);
            self.type_box.as(gtk.Widget).setVisible(0);
            self.setFeedback(switch (e) {
                error.TooFewSounds => tr("Not enough sounds in the loaded table for this exercise (at least 4 are needed; fewer if you chose attested only)."),
                error.NoComparablePair => tr("The loaded table has no pair of sounds differing in exactly one property."),
                error.OutOfMemory => tr("Out of memory."),
            });
            return;
        };
        self.q = q;
        self.attempts = 0;
        self.solved = false;
        self.shown_count += 1;
        self.updateCounts();
        var buf: [3000]u8 = undefined;
        self.prompt.setText(fmtOr(&buf, tr("(prompt too long)"), "{s}", .{q.prompt}).ptr);
        if (q.show_glyph) |cp| {
            var u: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(cp, &u) catch 0;
            var sb: [128]u8 = undefined;
            const span = fmtOr(&sb, "", "<span font_family=\"" ++ font_family ++ "\" size=\"300%\">{s}</span>", .{u[0..n]});
            var mb: [512]u8 = undefined;
            self.glyph.setMarkup(i18n.fmt(&mb, tr("Sound B: {glyph}"), .{ .glyph = span }).ptr);
        } else self.glyph.setText("");
        const mc = q.kind != .construct;
        self.opt_box.as(gtk.Widget).setVisible(@intFromBool(mc));
        self.type_box.as(gtk.Widget).setVisible(@intFromBool(!mc));
        for (self.opt_btns, 0..) |b, i| {
            const show = mc and i < q.options.len;
            b.as(gtk.Widget).setVisible(@intFromBool(show));
            if (!show) continue;
            const o = q.options[i];
            const lab = gtk.Label.new(null);
            var ob: [200]u8 = undefined;
            if (o.glyph != null) {
                lab.setMarkup(fmtOr(&ob, "", "<span font_family=\"" ++ font_family ++ "\" size=\"300%\">{s}</span>", .{o.text}).ptr);
            } else lab.setText(fmtOr(&ob, "", "{s}", .{o.text}).ptr);
            b.setChild(lab.as(gtk.Widget));
            b.as(gtk.Widget).setSensitive(1);
        }
        self.entry.as(gtk.Editable).setText("");
        self.setFeedback(if (mc) tr("Choose an answer. You can try again if it is wrong.") else tr("Type the code and press Check or Enter. You can try again if it is wrong."));
    }

    fn setFeedback(self: *PracticeView, text: []const u8) void {
        var buf: [3600]u8 = undefined;
        self.feedback.setText(fmtOr(&buf, tr("(message too long)"), "{s}", .{text}).ptr);
    }

    fn updateCounts(self: *PracticeView) void {
        var buf: [400]u8 = undefined;
        self.counts.setText(i18n.fmt(&buf, tr("This session: {shown} question(s) shown, {solved} solved at the first try. Counts are not saved."), .{ .shown = self.shown_count, .solved = self.first_try }).ptr);
    }

    fn judged(self: *PracticeView, correct: bool) void {
        const q = &(self.q orelse return);
        self.attempts += 1;
        if (correct) {
            if (!self.solved and self.attempts == 1) self.first_try += 1;
            self.solved = true;
            self.updateCounts();
            var buf: [7000]u8 = undefined;
            self.setFeedback(i18n.fmt(&buf, tr("Correct. {explanation}"), .{ .explanation = q.explanation }));
        } else {
            self.setFeedback(tr("Not quite. Try again, or press Show answer."));
        }
    }

    fn onOption(_: *gtk.Button, ctx: *OptCtx) callconv(.c) void {
        const self = ctx.view;
        const q = &(self.q orelse return);
        if (self.solved) return;
        self.judged(q.isCorrectOption(ctx.index));
    }

    fn check(self: *PracticeView) void {
        const q = &(self.q orelse return);
        if (q.kind != .construct or self.solved) return;
        const text = std.mem.span(self.entry.as(gtk.Editable).getText());
        if (std.mem.trim(u8, text, " \t").len == 0) return self.setFeedback(tr("Type a typing code first."));
        self.judged(q.isCorrectText(text));
    }

    fn onCheck(_: *gtk.Button, self: *PracticeView) callconv(.c) void {
        self.check();
    }

    fn onActivate(_: *gtk.Entry, self: *PracticeView) callconv(.c) void {
        self.check();
    }

    fn onShow(_: *gtk.Button, self: *PracticeView) callconv(.c) void {
        const q = &(self.q orelse return self.setFeedback(tr("Press New question first.")));
        self.solved = true; // revealed: no further credit for this question
        var buf: [7000]u8 = undefined;
        self.setFeedback(i18n.fmt(&buf, tr("Answer: {explanation}"), .{ .explanation = q.explanation }));
    }
};

fn fmtZ(buf: []u8, comptime f: []const u8, args: anytype) ?[:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch null;
}

fn fmtOr(buf: []u8, fallback: [:0]const u8, comptime f: []const u8, args: anytype) [:0]const u8 {
    return fmtZ(buf, f, args) orelse fallback;
}
