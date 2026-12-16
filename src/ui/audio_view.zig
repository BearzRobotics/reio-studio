// SPDX-License-Identifier: GPL-2.0-or-later
//! The Audio tab (SPECS 7.5): play reference clips and your own recordings, and record.
//!
//! Rules this view keeps:
//!  * the microphone is opened only when "Record" is pressed, and closed when recording stops;
//!  * while recording, the tab shows "RECORDING" with the elapsed time and a level meter, and the
//!    window title starts with "Recording";
//!  * a recording is saved when it stops (the Stop button, the length limit, or closing the
//!    window), as a WAV file in the recordings folder; nothing is uploaded or analysed;
//!  * clips from other people are listed only with their author, source and licence, and the
//!    file must still match its stored checksum when played;
//!  * a clip's link to a sound is the clip owner's claim and is shown as not reviewed.
//!
//! All GTK calls run on the main thread. The audio threads never call into this file: a timer
//! polls the devices. Environment REIO_STUDIO_AUDIO=null selects a silent test device.

const std = @import("std");
const gio = @import("gio2");
const glib = @import("glib2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const reio = @import("reio_core");
const audio = @import("audio");
const recordings = @import("recordings");
const files = @import("files");
const Browser = @import("browser.zig").Browser;
const i18n = @import("i18n");
const tr = i18n.tr;
const clips = reio.clips;

const Which = enum { mine, reference };
const Row = struct { which: Which, id: []u8 };
const Pending = enum { none, pick_clip };

pub const AudioView = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    window: *gtk.Window,
    browser: *Browser,
    recordings_dir: ?[]const u8,
    clips_dir: ?[]const u8,
    sample_rate: u32,
    max_seconds: u32,
    device: audio.Device = .system,

    mine: ?recordings.Store = null,
    reference: ?recordings.Store = null,
    rows: std.ArrayList(Row) = .empty,
    selected: ?usize = null,
    updating: bool = false,

    recorder: ?audio.Recorder = null,
    /// `U+XXXX` chosen when Record was pressed (or empty); kept as plain data so saving at shutdown
    /// never has to read a widget.
    rec_sound: [16]u8 = undefined,
    rec_sound_len: usize = 0,
    /// Set when the window is destroyed: from then on no widget may be touched.
    gone: bool = false,
    player: ?audio.Player = null,
    timer: c_uint = 0,
    pending: Pending = .none,
    picked_bytes: ?[]u8 = null,
    picked_name: []const u8 = "",

    note: *gtk.Label = undefined,
    rec_btn: *gtk.Button = undefined,
    stop_btn: *gtk.Button = undefined,
    link_check: *gtk.CheckButton = undefined,
    state_label: *gtk.Label = undefined,
    level: *gtk.ProgressBar = undefined,
    list: *gtk.ListBox = undefined,
    detail: *gtk.Label = undefined,
    play_btn: *gtk.Button = undefined,
    stopplay_btn: *gtk.Button = undefined,
    delete_btn: *gtk.Button = undefined,
    status: *gtk.Label = undefined,
    f_file: *gtk.Label = undefined,
    f_id: *gtk.Entry = undefined,
    f_title: *gtk.Entry = undefined,
    f_author: *gtk.Entry = undefined,
    f_url: *gtk.Entry = undefined,
    f_licence: *gtk.Entry = undefined,
    f_licence_url: *gtk.Entry = undefined,
    f_label: *gtk.Entry = undefined,
    f_sound: *gtk.Entry = undefined,

    pub fn build(self: *AudioView) *gtk.Box {
        const root = gtk.Box.new(.vertical, 6);
        const rw = root.as(gtk.Widget);
        rw.setMarginTop(6);
        rw.setMarginBottom(6);
        rw.setMarginStart(6);
        rw.setMarginEnd(6);

        self.note = gtk.Label.new(null);
        self.note.setXalign(0);
        self.note.setWrap(1);
        root.append(self.note.as(gtk.Widget));

        const bar = gtk.Box.new(.horizontal, 6);
        self.rec_btn = self.button(bar, tr("● Record"), tr("Start recording from the default microphone"), &onRecord);
        self.stop_btn = self.button(bar, tr("■ Stop and save"), tr("Stop recording and save the recording"), &onStopRecording);
        self.link_check = gtk.CheckButton.newWithLabel(tr("Link the next recording to the sound selected in the Explorer").ptr);
        bar.append(self.link_check.as(gtk.Widget));
        root.append(bar.as(gtk.Widget));

        self.state_label = gtk.Label.new(tr("Not recording.").ptr);
        self.state_label.setXalign(0);
        root.append(self.state_label.as(gtk.Widget));
        self.level = gtk.ProgressBar.new();
        root.append(self.level.as(gtk.Widget));

        // Messages go here, above the list, so they stay visible when the add-clip form is open.
        self.status = gtk.Label.new("");
        self.status.setXalign(0);
        self.status.setWrap(1);
        root.append(self.status.as(gtk.Widget));

        self.list = gtk.ListBox.new();
        self.list.setSelectionMode(.single);
        _ = gtk.ListBox.signals.row_selected.connect(self.list, *AudioView, &onRowSelected, self, .{});
        const sc = gtk.ScrolledWindow.new();
        sc.setChild(self.list.as(gtk.Widget));
        sc.as(gtk.Widget).setVexpand(1);
        sc.as(gtk.Widget).setSizeRequest(-1, 150);
        root.append(sc.as(gtk.Widget));

        const pb = gtk.Box.new(.horizontal, 6);
        self.play_btn = self.button(pb, tr("▶ Play"), tr("Play the selected clip"), &onPlay);
        self.stopplay_btn = self.button(pb, tr("■ Stop playing"), tr("Stop playback"), &onStopPlaying);
        self.delete_btn = self.button(pb, tr("Delete…"), tr("Delete the selected clip (asks first)"), &onDelete);
        root.append(pb.as(gtk.Widget));

        self.detail = gtk.Label.new(tr("Select a clip to see where it comes from.").ptr);
        self.detail.setXalign(0);
        self.detail.setWrap(1);
        self.detail.setSelectable(1);
        root.append(self.detail.as(gtk.Widget));

        const ex = gtk.Expander.new(tr("Add a clip made by someone else (you must have the right to use it)").ptr);
        const form = gtk.Box.new(.vertical, 4);
        const fb = gtk.Box.new(.horizontal, 6);
        _ = self.button(fb, tr("Choose WAV file…"), tr("Pick a 16-bit PCM WAV file"), &onChooseFile);
        self.f_file = gtk.Label.new(tr("No file chosen.").ptr);
        self.f_file.setXalign(0);
        fb.append(self.f_file.as(gtk.Widget));
        form.append(fb.as(gtk.Widget));
        self.f_id = self.field(form, tr("Short id (lower-case letters, digits, . _ -)"));
        self.f_title = self.field(form, tr("Title (optional)"));
        self.f_author = self.field(form, tr("Author / speaker (required)"));
        self.f_url = self.field(form, tr("Source address, https://… (required)"));
        self.f_licence = self.field(form, tr("Licence, e.g. CC0-1.0 or CC-BY-SA-4.0 (required)"));
        self.f_licence_url = self.field(form, tr("Licence address (optional)"));
        self.f_label = self.field(form, tr("The source's own label for the sound, e.g. its IPA name (optional)"));
        self.f_sound = self.field(form, tr("Sound it shows, as U+XXXX in upper case (optional; your claim, kept as not reviewed)"));
        _ = self.button(form, tr("Add clip"), tr("Copy the file into the clip library with this provenance"), &onAddClip);
        // The form is long: scroll it inside a limited height instead of growing the window.
        const fsc = gtk.ScrolledWindow.new();
        fsc.setChild(form.as(gtk.Widget));
        fsc.setPropagateNaturalHeight(1);
        fsc.setMaxContentHeight(230);
        ex.setChild(fsc.as(gtk.Widget));
        root.append(ex.as(gtk.Widget));

        _ = gtk.Widget.signals.destroy.connect(self.window.as(gtk.Widget), *AudioView, &onWindowDestroy, self, .{});
        self.openStores();
        self.refresh();
        self.syncButtons();
        return root;
    }

    /// Stops what is running. A recording in progress is saved first.
    pub fn deinit(self: *AudioView) void {
        if (self.recorder != null) self.finishRecording(false); // widgets are already gone
        if (self.player) |*p| p.close();
        self.player = null;
        self.clearRows();
        self.rows.deinit(self.gpa);
        if (self.picked_bytes) |b| self.gpa.free(b);
        if (self.mine) |*s| s.deinit();
        if (self.reference) |*s| s.deinit();
    }

    // ---- small widget helpers ----

    fn button(self: *AudioView, box: *gtk.Box, label: [:0]const u8, tip: [:0]const u8, cb: *const fn (*gtk.Button, *AudioView) callconv(.c) void) *gtk.Button {
        const b = gtk.Button.newWithLabel(label.ptr);
        b.as(gtk.Widget).setTooltipText(tip.ptr);
        _ = gtk.Button.signals.clicked.connect(b, *AudioView, cb, self, .{});
        box.append(b.as(gtk.Widget));
        return b;
    }

    fn field(_: *AudioView, box: *gtk.Box, label: [:0]const u8) *gtk.Entry {
        const l = gtk.Label.new(label.ptr);
        l.setXalign(0);
        box.append(l.as(gtk.Widget));
        const e = gtk.Entry.new();
        e.as(gtk.Widget).setHexpand(1);
        box.append(e.as(gtk.Widget));
        return e;
    }

    fn setStatus(self: *AudioView, text: []const u8) void {
        var buf: [1800]u8 = undefined;
        self.status.setText(fmtOr(&buf, tr("(message too long to show)"), "{s}", .{text}).ptr);
    }

    fn entryText(e: *gtk.Entry) []const u8 {
        return std.mem.trim(u8, std.mem.span(e.as(gtk.Editable).getText()), " \t");
    }

    // ---- stores ----

    fn openStores(self: *AudioView) void {
        var note_buf: [3000]u8 = undefined;
        var msg: []const u8 = "";
        if (self.recordings_dir) |d| {
            if (recordings.Store.open(self.gpa, self.io, d, &msg)) |s| self.mine = s else |e| {
                var b: [1400]u8 = undefined;
                var en: [64]u8 = undefined;
                self.setStatus(i18n.fmt(&b, tr("Your recordings folder {dir} cannot be used ({err}: {msg}). Recording is off; it is not overwritten."), .{ .dir = d, .err = std.fmt.bufPrint(&en, "{t}", .{e}) catch "", .msg = msg }));
            }
        } else self.setStatus(tr("No folder for recordings could be found (no home directory), so recording is off. Set audio.recordings_dir in the configuration file."));
        if (self.clips_dir) |d| {
            if (recordings.Store.open(self.gpa, self.io, d, &msg)) |s| self.reference = s else |e| {
                var b: [1400]u8 = undefined;
                var en: [64]u8 = undefined;
                self.setStatus(i18n.fmt(&b, tr("The clip library folder {dir} cannot be used ({err}: {msg}). It is not overwritten."), .{ .dir = d, .err = std.fmt.bufPrint(&en, "{t}", .{e}) catch "", .msg = msg }));
            }
        }
        const text = i18n.fmt(&note_buf, tr("Reference clips are only ever played from the library you add them to, each with its author, source and licence; this program ships none. Recording starts only when you press Record and stops when you press Stop. Recordings are saved as WAV files in {dir} (change it with audio.recordings_dir in the configuration file). Nothing is uploaded, and the program does not analyse or score what you record."), .{ .dir = self.recordings_dir orelse tr("(no folder available)") });
        self.note.setText(text.ptr);
    }

    fn clearRows(self: *AudioView) void {
        for (self.rows.items) |r| self.gpa.free(r.id);
        self.rows.clearRetainingCapacity();
    }

    fn storeOf(self: *AudioView, w: Which) ?*recordings.Store {
        return switch (w) {
            .mine => if (self.mine) |*s| s else null,
            .reference => if (self.reference) |*s| s else null,
        };
    }

    fn clipOf(self: *AudioView, row: Row) ?clips.Clip {
        const s = self.storeOf(row.which) orelse return null;
        const i = s.lib.find(row.id) orelse return null;
        return s.lib.clips.items[i];
    }

    fn refresh(self: *AudioView) void {
        self.updating = true;
        defer self.updating = false;
        self.list.removeAll();
        self.clearRows();
        self.selected = null;
        const order = [_]Which{ .mine, .reference };
        for (order) |w| {
            const s = self.storeOf(w) orelse continue;
            var i = s.lib.clips.items.len;
            while (i > 0) { // newest first
                i -= 1;
                const c = s.lib.clips.items[i];
                const id = self.gpa.dupe(u8, c.id) catch continue;
                self.rows.append(self.gpa, .{ .which = w, .id = id }) catch {
                    self.gpa.free(id);
                    continue;
                };
                var buf: [2800]u8 = undefined;
                const text = switch (w) {
                    .mine => i18n.fmt(&buf, tr("your recording  ·  {title}  ·  {created}{linked}"), .{ .title = if (c.title.len > 0) c.title else c.id, .created = c.created, .linked = if (c.sound.len > 0) tr("  ·  linked to a sound") else "" }),
                    .reference => i18n.fmt(&buf, tr("from {author}  ·  {title}  ·  {licence}"), .{ .author = c.author, .title = if (c.title.len > 0) c.title else c.id, .licence = c.licence }),
                };
                const lab = gtk.Label.new(text.ptr);
                lab.setXalign(0);
                self.list.append(lab.as(gtk.Widget));
            }
        }
        self.detail.setText(tr("Select a clip to see where it comes from.").ptr);
        if (self.rows.items.len == 0) self.detail.setText(tr("No clips yet. Press Record to make one, or add a clip made by someone else below.").ptr);
    }

    fn onRowSelected(_: *gtk.ListBox, row: ?*gtk.ListBoxRow, self: *AudioView) callconv(.c) void {
        if (self.updating) return;
        const r = row orelse {
            self.selected = null;
            self.syncButtons();
            return;
        };
        const i: usize = @intCast(r.getIndex());
        if (i >= self.rows.items.len) return;
        self.selected = i;
        self.showDetail(self.rows.items[i]);
        self.syncButtons();
    }

    fn showDetail(self: *AudioView, row: Row) void {
        const c = self.clipOf(row) orelse return;
        var buf: [6000]u8 = undefined;
        var w: std.Io.Writer = .fixed(&buf);
        var tb: [3000]u8 = undefined;
        const ok = blk: {
            w.writeAll(i18n.fmt(&tb, tr("{kind} · id {id} · file {file}\n"), .{ .kind = if (row.which == .mine) tr("Your recording") else tr("Clip made by someone else"), .id = c.id, .file = c.file })) catch break :blk false;
            if (c.created.len > 0) w.writeAll(i18n.fmt(&tb, tr("Made: {created}\n"), .{ .created = c.created })) catch break :blk false;
            if (c.author.len > 0) w.writeAll(i18n.fmt(&tb, tr("Author: {author}\n"), .{ .author = c.author })) catch break :blk false;
            if (c.source_url.len > 0) w.writeAll(i18n.fmt(&tb, tr("Source: {url}\n"), .{ .url = c.source_url })) catch break :blk false;
            if (c.licence.len > 0) {
                var ub: [1000]u8 = undefined;
                const lu = if (c.licence_url.len > 0) (std.fmt.bufPrint(&ub, " · {s}", .{c.licence_url}) catch "") else "";
                w.writeAll(i18n.fmt(&tb, tr("Licence: {licence}{url}\n"), .{ .licence = c.licence, .url = lu })) catch break :blk false;
            }
            if (c.source_label.len > 0) w.writeAll(i18n.fmt(&tb, tr("The source calls it: {label}\n"), .{ .label = c.source_label })) catch break :blk false;
            if (c.sound.len > 0) w.writeAll(i18n.fmt(&tb, tr("Linked to sound {sound}: {review} (a claim by whoever added the clip; the link is not reviewed)\n"), .{ .sound = c.sound, .review = if (c.sound_review == .reviewed) tr("marked reviewed") else tr("not reviewed") })) catch break :blk false;
            if (c.notes.len > 0) w.writeAll(i18n.fmt(&tb, tr("Notes: {notes}\n"), .{ .notes = c.notes })) catch break :blk false;
            break :blk true;
        };
        _ = ok;
        var out: [6100]u8 = undefined; // not `buf`: formatting a writer's own buffer into itself overlaps
        const z = fmtOr(&out, tr("(details too long to show)"), "{s}", .{w.buffered()});
        self.detail.setText(z.ptr);
    }

    fn syncButtons(self: *AudioView) void {
        const recording = self.recorder != null;
        self.rec_btn.as(gtk.Widget).setSensitive(@intFromBool(!recording and self.mine != null));
        self.stop_btn.as(gtk.Widget).setSensitive(@intFromBool(recording));
        self.play_btn.as(gtk.Widget).setSensitive(@intFromBool(!recording and self.selected != null));
        self.stopplay_btn.as(gtk.Widget).setSensitive(@intFromBool(self.player != null));
        self.delete_btn.as(gtk.Widget).setSensitive(@intFromBool(!recording and self.selected != null));
    }

    // ---- timer ----

    fn ensureTimer(self: *AudioView) void {
        if (self.timer == 0) self.timer = glib.timeoutAdd(50, &onTick, self);
    }

    fn onWindowDestroy(_: *gtk.Widget, self: *AudioView) callconv(.c) void {
        self.gone = true;
    }

    fn onTick(data: ?*anyopaque) callconv(.c) c_int {
        const self: *AudioView = @ptrCast(@alignCast(data.?));
        if (self.gone) {
            self.timer = 0;
            return 0; // window destroyed: stop without touching any widget; deinit saves a running recording
        }
        if (self.recorder) |*r| {
            r.poll() catch {};
            const peak = r.peak();
            const frac = @as(f64, @floatFromInt(peak)) / 32767.0;
            self.level.setFraction(frac);
            const secs = r.durationMs() / 1000;
            var buf: [480]u8 = undefined;
            var eb: [24]u8 = undefined;
            var lb: [24]u8 = undefined;
            self.state_label.setText(i18n.fmt(&buf, tr("● RECORDING  {elapsed}  level {level}%  (stops by itself at {limit})"), .{
                .elapsed = std.fmt.bufPrint(&eb, "{d}:{d:0>2}", .{ secs / 60, secs % 60 }) catch "",
                .level = @as(u32, peak) * 100 / 32767,
                .limit = std.fmt.bufPrint(&lb, "{d}:{d:0>2}", .{ self.max_seconds / 60, self.max_seconds % 60 }) catch "",
            }).ptr);
            if (r.full) {
                self.finishRecording(true);
                self.setStatus(tr("The length limit was reached, so recording stopped and was saved. Raise audio.max_recording_seconds in the configuration file for longer takes."));
            }
        }
        if (self.player) |*p| {
            if (p.isDone()) {
                p.close();
                self.player = null;
                self.setStatus(tr("Finished playing."));
                self.syncButtons();
            }
        }
        if (self.recorder == null and self.player == null) {
            self.timer = 0;
            return 0; // remove the source
        }
        return 1;
    }

    // ---- recording ----

    fn onRecord(_: *gtk.Button, self: *AudioView) callconv(.c) void {
        if (self.recorder != null or self.mine == null) return;
        if (self.player) |*p| {
            p.close();
            self.player = null;
        }
        const rec = audio.Recorder.start(self.gpa, self.sample_rate, 1, self.max_seconds, self.device) catch {
            self.setStatus(tr("No microphone could be opened. Check that one is connected, that this program is allowed to use it, and that the sound system (PulseAudio, PipeWire or ALSA on Linux; the Windows microphone privacy setting) is running. Nothing was recorded."));
            return;
        };
        self.recorder = rec;
        self.rec_sound_len = 0;
        if (self.link_check.getActive() != 0) {
            if (self.browser.selected) |sel| {
                const txt = std.fmt.bufPrint(&self.rec_sound, "U+{X:0>4}", .{self.browser.ds.sounds[sel].codepoint}) catch "";
                self.rec_sound_len = txt.len;
            }
        }
        self.window.setTitle(tr("Recording - RE_iO Studio").ptr);
        self.setStatus(tr("Recording started."));
        self.ensureTimer();
        self.syncButtons();
    }

    fn onStopRecording(_: *gtk.Button, self: *AudioView) callconv(.c) void {
        if (self.recorder == null) return;
        self.finishRecording(true);
    }

    /// Stops the microphone and saves what was recorded. With `ui` false (window already destroyed,
    /// at shutdown) no widget is touched; a failure is reported on standard error instead.
    fn finishRecording(self: *AudioView, ui: bool) void {
        var rec = self.recorder orelse return;
        self.recorder = null;
        rec.stop();
        defer rec.deinit();
        if (ui) {
            self.window.setTitle("RE_iO Studio");
            self.state_label.setText(tr("Not recording.").ptr);
            self.level.setFraction(0);
            self.syncButtons();
        }
        if (rec.samples.items.len == 0) {
            if (ui) self.setStatus(tr("Nothing was captured, so nothing was saved."));
            return;
        }
        const s = if (self.mine) |*m| m else {
            if (ui) self.setStatus(tr("There is no recordings folder, so the recording could not be saved.")) else std.debug.print("reio-studio: no recordings folder; the recording was not saved\n", .{});
            return;
        };
        const sound = self.rec_sound[0..self.rec_sound_len];
        const id = s.saveRecording(rec.samples.items, rec.rate, rec.channels, sound, "") catch |e| {
            var b: [1000]u8 = undefined;
            var en: [64]u8 = undefined;
            if (ui) self.setStatus(i18n.fmt(&b, tr("The recording could not be saved ({err}). It is lost."), .{ .err = std.fmt.bufPrint(&en, "{t}", .{e}) catch "" })) else std.debug.print("reio-studio: the recording could not be saved ({t})\n", .{e});
            return;
        };
        if (!ui) return;
        var b: [1000]u8 = undefined;
        self.setStatus(i18n.fmt(&b, tr("Saved {id} ({seconds} s){linked}."), .{ .id = id, .seconds = rec.durationMs() / 1000, .linked = if (sound.len > 0) tr(", linked to the sound selected in the Explorer (not reviewed)") else "" }));
        self.refresh();
    }

    // ---- playback ----

    fn onPlay(_: *gtk.Button, self: *AudioView) callconv(.c) void {
        const i = self.selected orelse return;
        const row = self.rows.items[i];
        const store = self.storeOf(row.which) orelse return;
        if (self.player) |*p| {
            p.close();
            self.player = null;
        }
        var clip = store.load(row.id) catch |e| {
            var b: [1000]u8 = undefined;
            return self.setStatus(i18n.fmt(&b, tr("Not played: {reason}."), .{ .reason = switch (e) {
                error.ChecksumMismatch => tr("the file no longer matches the checksum recorded when it was added, so it was not trusted"),
                error.NotAWavFile => tr("the file is not a WAV file this program can read"),
                else => tr("the file could not be read"),
            } }));
        };
        defer clip.deinit(self.gpa);
        self.player = audio.Player.start(clip.samples, clip.info.rate, clip.info.channels, self.device) catch {
            return self.setStatus(tr("No sound output could be opened, so nothing was played. Check the sound system and the output device."));
        };
        self.setStatus(tr("Playing…"));
        self.ensureTimer();
        self.syncButtons();
    }

    fn onStopPlaying(_: *gtk.Button, self: *AudioView) callconv(.c) void {
        if (self.player) |*p| p.close();
        self.player = null;
        self.setStatus(tr("Stopped."));
        self.syncButtons();
    }

    // ---- delete ----

    fn onDelete(_: *gtk.Button, self: *AudioView) callconv(.c) void {
        const i = self.selected orelse return;
        const ask = gtk.AlertDialog.new(tr("Delete this clip?").ptr);
        ask.setDetail(tr("The clip and its file are removed from the library and cannot be restored.").ptr);
        ask.setButtons(@ptrCast(&[_]?[*:0]const u8{ tr("Cancel").ptr, tr("Delete").ptr, null }));
        ask.setCancelButton(0);
        ask.setDefaultButton(0);
        const ctx = self.gpa.create(DeleteCtx) catch return;
        ctx.* = .{ .view = self, .which = self.rows.items[i].which, .id = self.gpa.dupe(u8, self.rows.items[i].id) catch {
            self.gpa.destroy(ctx);
            return;
        } };
        ask.choose(self.window, null, &onDeleteAnswer, ctx);
    }

    const DeleteCtx = struct { view: *AudioView, which: Which, id: []u8 };

    fn onDeleteAnswer(src: ?*gobject.Object, res: *gio.AsyncResult, data: ?*anyopaque) callconv(.c) void {
        const ctx: *DeleteCtx = @ptrCast(@alignCast(data.?));
        const view = ctx.view;
        defer {
            view.gpa.free(ctx.id);
            view.gpa.destroy(ctx);
        }
        const dlg: *gtk.AlertDialog = @ptrCast(@alignCast(src.?));
        var err: ?*glib.Error = null;
        const choice = dlg.chooseFinish(res, &err);
        if (err) |e| {
            e.free();
            return;
        }
        if (choice != 1) return;
        if (view.player) |*p| p.close();
        view.player = null;
        const store = view.storeOf(ctx.which) orelse return;
        store.delete(ctx.id) catch |e| {
            var b: [1000]u8 = undefined;
            view.setStatus(i18n.fmt(&b, tr("Delete: {reason}"), .{ .reason = if (e == error.StorageFailed) tr("the entry was removed but its file could not be deleted; remove the file by hand") else tr("the library could not be updated, nothing was deleted") }));
            view.refresh();
            return;
        };
        view.setStatus(tr("Deleted."));
        view.refresh();
        view.syncButtons();
    }

    // ---- adding someone else's clip ----

    fn onChooseFile(_: *gtk.Button, self: *AudioView) callconv(.c) void {
        const dlg = gtk.FileDialog.new();
        dlg.setTitle(tr("Choose a WAV file").ptr);
        dlg.open(self.window, null, &onFileChosen, self);
    }

    fn onFileChosen(src: ?*gobject.Object, res: *gio.AsyncResult, data: ?*anyopaque) callconv(.c) void {
        const self: *AudioView = @ptrCast(@alignCast(data.?));
        const dlg: *gtk.FileDialog = @ptrCast(@alignCast(src.?));
        var err: ?*glib.Error = null;
        const file = dlg.openFinish(res, &err) orelse {
            if (err) |e| e.free();
            return;
        };
        defer file.as(gobject.Object).unref();
        const cpath = file.getPath() orelse return self.setStatus(tr("That location has no local path."));
        defer glib.free(cpath);
        const path = std.mem.span(cpath);
        const bytes = files.readAll(self.gpa, self.io, path) catch {
            return self.setStatus(tr("That file could not be read (it may be missing, unreadable or over 8 MiB)."));
        };
        if (self.picked_bytes) |b| self.gpa.free(b);
        self.picked_bytes = bytes;
        var b: [700]u8 = undefined;
        self.f_file.setText(fmtOr(&b, tr("File chosen."), "{s}", .{std.fs.path.basename(path)}).ptr);
    }

    fn onAddClip(_: *gtk.Button, self: *AudioView) callconv(.c) void {
        const store = self.reference orelse return self.setStatus(tr("There is no clip library folder, so nothing can be added."));
        _ = store;
        const bytes = self.picked_bytes orelse return self.setStatus(tr("Choose a WAV file first."));
        const id = entryText(self.f_id);
        var file_buf: [96]u8 = undefined;
        const rel = std.fmt.bufPrint(&file_buf, "clips/{s}.wav", .{id}) catch return self.setStatus(tr("The id is too long."));
        const meta: clips.Input = .{
            .id = id,
            .kind = .reference,
            .file = rel,
            .title = entryText(self.f_title),
            .sound = entryText(self.f_sound),
            .source_label = entryText(self.f_label),
            .author = entryText(self.f_author),
            .source_url = entryText(self.f_url),
            .licence = entryText(self.f_licence),
            .licence_url = entryText(self.f_licence_url),
        };
        self.reference.?.importReference(bytes, meta) catch |e| {
            return self.setStatus(switch (e) {
                error.EmptyId, error.BadId => tr("The id must be 1 to 64 characters: lower-case letters, digits, . _ -, not starting with a dot."),
                error.DuplicateId => tr("A clip with this id already exists."),
                error.MissingAuthor => tr("The author (or speaker) is required."),
                error.MissingSource => tr("The source address is required."),
                error.BadSourceUrl => tr("The source address must start with https:// or http://."),
                error.MissingLicence => tr("The licence is required: a clip without a stated licence is not added."),
                error.BadSound => tr("The sound must look like U+E000 (upper-case hex), or be left empty."),
                error.NotAWavFile => tr("That file is not a 16-bit PCM WAV file this program can read (mono or stereo, 8 to 96 kHz)."),
                error.FieldTooLong => tr("A field is too long."),
                error.StorageFailed => tr("The clip could not be written to the library folder."),
                else => tr("The clip could not be added."),
            });
        };
        self.f_id.as(gtk.Editable).setText("");
        self.f_title.as(gtk.Editable).setText("");
        self.f_label.as(gtk.Editable).setText("");
        self.f_sound.as(gtk.Editable).setText("");
        self.f_file.setText(tr("No file chosen.").ptr);
        self.gpa.free(self.picked_bytes.?);
        self.picked_bytes = null;
        self.setStatus(tr("Clip added with its author, source and licence."));
        self.refresh();
    }
};

fn fmtZ(buf: []u8, comptime f: []const u8, args: anytype) ?[:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch null;
}

fn fmtOr(buf: []u8, fallback: [:0]const u8, comptime f: []const u8, args: anytype) [:0]const u8 {
    return fmtZ(buf, f, args) orelse fallback;
}
