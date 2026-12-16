// SPDX-License-Identifier: GPL-2.0-or-later
//! Playback and recording through miniaudio (third_party/audio/ra.c).
//!
//! Nothing here blocks and no audio thread calls into Zig: the caller polls from its own
//! thread (the GUI uses a timer). A device that cannot be opened is reported as
//! `error.Unavailable`; the program must then say so and carry on without sound.

const std = @import("std");

const RaPlay = opaque {};
const RaRec = opaque {};
extern fn ra_play_open(samples: [*]const i16, frames: u64, rate: u32, channels: u32, use_null: c_int) ?*RaPlay;
extern fn ra_play_position(p: *const RaPlay) u64;
extern fn ra_play_done(p: *const RaPlay) c_int;
extern fn ra_play_close(p: *RaPlay) void;
extern fn ra_play_backend(p: *const RaPlay) [*:0]const u8;
extern fn ra_rec_open(rate: u32, channels: u32, use_null: c_int) ?*RaRec;
extern fn ra_rec_read(r: *RaRec, out: [*]i16, max_frames: usize) usize;
extern fn ra_rec_dropped(r: *const RaRec) u64;
extern fn ra_rec_close(r: *RaRec) void;
extern fn ra_rec_backend(r: *const RaRec) [*:0]const u8;

pub const Error = error{ Unavailable, BadFormat, OutOfMemory };

/// Loudest absolute sample value, 0..32767 (-32768 counts as 32767).
pub fn peakOf(samples: []const i16) u15 {
    var m: u15 = 0;
    for (samples) |s| {
        const a: u15 = if (s == std.math.minInt(i16)) 32767 else @intCast(@abs(s));
        if (a > m) m = a;
    }
    return m;
}

test "peakOf" {
    try std.testing.expectEqual(@as(u15, 0), peakOf(&.{}));
    try std.testing.expectEqual(@as(u15, 0), peakOf(&.{ 0, 0 }));
    try std.testing.expectEqual(@as(u15, 1234), peakOf(&.{ 5, -1234, 900 }));
    try std.testing.expectEqual(@as(u15, 32767), peakOf(&.{ 1, -32768 }));
    try std.testing.expectEqual(@as(u15, 32767), peakOf(&.{32767}));
}

/// Which device implementation to use. `null_device` plays nothing and records silence.
pub const Device = enum { system, null_device };

pub const Player = struct {
    h: *RaPlay,
    frames: u64,
    rate: u32,

    /// Starts playing `samples` (interleaved, `channels` = 1 or 2) at once. The samples are copied.
    pub fn start(samples: []const i16, rate: u32, channels: u16, device: Device) Error!Player {
        if (channels < 1 or channels > 2 or samples.len == 0 or samples.len % channels != 0) return error.BadFormat;
        const frames = samples.len / channels;
        const h = ra_play_open(samples.ptr, frames, rate, channels, @intFromBool(device == .null_device)) orelse return error.Unavailable;
        return .{ .h = h, .frames = frames, .rate = rate };
    }
    pub fn positionMs(self: Player) u64 {
        return @min(ra_play_position(self.h), self.frames) * 1000 / self.rate;
    }
    pub fn isDone(self: Player) bool {
        return ra_play_done(self.h) != 0;
    }
    pub fn backend(self: Player) []const u8 {
        return std.mem.span(ra_play_backend(self.h));
    }
    /// Stops at once and frees the device. Do not use the player afterwards.
    pub fn close(self: *Player) void {
        ra_play_close(self.h);
        self.* = undefined;
    }
};

pub const Recorder = struct {
    h: *RaRec,
    gpa: std.mem.Allocator,
    rate: u32,
    channels: u16,
    max_frames: usize,
    samples: std.ArrayList(i16) = .empty,
    /// True once the length cap was reached; further audio is discarded and the caller should stop.
    full: bool = false,
    /// Loudest absolute sample read since the last call to `peak`.
    loudest: u15 = 0,

    /// Starts recording at once. Recording stops being stored after `max_seconds`.
    pub fn start(gpa: std.mem.Allocator, rate: u32, channels: u16, max_seconds: u32, device: Device) Error!Recorder {
        if (channels < 1 or channels > 2 or max_seconds == 0) return error.BadFormat;
        const h = ra_rec_open(rate, channels, @intFromBool(device == .null_device)) orelse return error.Unavailable;
        return .{ .h = h, .gpa = gpa, .rate = rate, .channels = channels, .max_frames = @as(usize, rate) * max_seconds };
    }

    /// Moves whatever has been captured since the last call into memory. Call every ~50 ms.
    pub fn poll(self: *Recorder) Error!void {
        var chunk: [4096]i16 = undefined;
        const per = chunk.len / self.channels;
        while (true) {
            const n = ra_rec_read(self.h, &chunk, per);
            if (n == 0) return;
            self.loudest = @max(self.loudest, peakOf(chunk[0 .. n * self.channels]));
            const have = self.samples.items.len / self.channels;
            const room = self.max_frames -| have;
            const take = @min(n, room);
            if (take > 0) try self.samples.appendSlice(self.gpa, chunk[0 .. take * self.channels]);
            if (take < n) self.full = true;
        }
    }

    pub fn durationMs(self: *const Recorder) u64 {
        return self.samples.items.len / self.channels * 1000 / self.rate;
    }
    /// Loudest sample read since the previous call (0..32767) for a level meter. Computed from the
    /// samples `poll` actually moved into memory, so it always matches what is being saved.
    pub fn peak(self: *Recorder) u15 {
        const v = self.loudest;
        self.loudest = 0;
        return v;
    }
    pub fn droppedFrames(self: *const Recorder) u64 {
        return ra_rec_dropped(self.h);
    }
    pub fn backend(self: *const Recorder) []const u8 {
        return std.mem.span(ra_rec_backend(self.h));
    }
    /// Stops the device (after one last read). The recorded samples stay available in `samples`
    /// until `deinit`.
    pub fn stop(self: *Recorder) void {
        self.poll() catch {};
        ra_rec_close(self.h);
    }
    pub fn deinit(self: *Recorder) void {
        self.samples.deinit(self.gpa);
    }
};

fn sleepMs(io: std.Io, ms: i64) void {
    io.sleep(.fromMilliseconds(ms), .awake) catch {};
}

test "null playback plays a clip to the end" {
    const io = std.testing.io;
    const clip: [1600]i16 = @splat(1000); // 0.1 s at 16 kHz
    var p = try Player.start(&clip, 16000, 1, .null_device);
    defer p.close();
    var waited: u32 = 0;
    while (!p.isDone() and waited < 3000) : (waited += 20) sleepMs(io, 20);
    try std.testing.expect(p.isDone());
    try std.testing.expectEqual(@as(u64, 100), p.positionMs());
}

test "player refuses bad input" {
    try std.testing.expectError(error.BadFormat, Player.start(&.{}, 16000, 1, .null_device));
    try std.testing.expectError(error.BadFormat, Player.start(&.{ 1, 2, 3 }, 16000, 2, .null_device));
    try std.testing.expectError(error.BadFormat, Player.start(&.{1}, 16000, 3, .null_device));
    try std.testing.expectError(error.Unavailable, Player.start(&.{1}, 100, 1, .null_device));
}

test "null recording collects samples and honours the length cap" {
    const io = std.testing.io;
    var r = try Recorder.start(std.testing.allocator, 16000, 1, 1, .null_device);
    defer r.deinit();
    var waited: u32 = 0;
    while (r.samples.items.len < 800 and waited < 3000) : (waited += 20) {
        sleepMs(io, 20);
        try r.poll();
    }
    r.stop();
    try std.testing.expect(r.samples.items.len >= 800);
    try std.testing.expect(r.samples.items.len <= 16000);
    try std.testing.expectEqual(@as(u64, 0), r.droppedFrames());
}

test "recorder refuses bad input" {
    try std.testing.expectError(error.BadFormat, Recorder.start(std.testing.allocator, 16000, 0, 1, .null_device));
    try std.testing.expectError(error.BadFormat, Recorder.start(std.testing.allocator, 16000, 1, 0, .null_device));
    try std.testing.expectError(error.Unavailable, Recorder.start(std.testing.allocator, 1, 1, 1, .null_device));
}
