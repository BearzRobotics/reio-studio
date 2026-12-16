// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! Minimal WAV (RIFF/WAVE) reading and writing: uncompressed 16-bit PCM only.
//!
//! The reader is for files that may come from anyone, so every length is checked against the
//! bytes actually present and against fixed limits. Nothing here does I/O.
//!
//! Supported on purpose: format tag 1 (PCM), 16 bits, 1 or 2 channels, 8000 to 96000 Hz.
//! Everything else is refused with a named error instead of being guessed at.

const std = @import("std");

pub const max_data_bytes: usize = 64 * 1024 * 1024;
pub const min_rate: u32 = 8000;
pub const max_rate: u32 = 96000;

pub const Error = error{
    NotWav,
    Truncated,
    UnsupportedFormat,
    BadChannels,
    BadRate,
    NoData,
    TooLarge,
    OutOfMemory,
};

pub const Info = struct {
    rate: u32,
    channels: u16,
    /// Number of frames (one sample per channel).
    frames: u64,

    pub fn durationMs(self: Info) u64 {
        return self.frames * 1000 / self.rate;
    }
};

pub const Clip = struct {
    info: Info,
    /// Interleaved samples; `info.frames * info.channels` entries. Owned by the allocator given to `parse`.
    samples: []i16,

    pub fn deinit(self: *Clip, gpa: std.mem.Allocator) void {
        gpa.free(self.samples);
        self.* = undefined;
    }
};

fn rd16(b: []const u8, at: usize) u16 {
    return std.mem.readInt(u16, b[at..][0..2], .little);
}
fn rd32(b: []const u8, at: usize) u32 {
    return std.mem.readInt(u32, b[at..][0..4], .little);
}

const Located = struct { info: Info, data: []const u8 };

fn locate(bytes: []const u8) Error!Located {
    if (bytes.len < 12) return error.NotWav;
    if (!std.mem.eql(u8, bytes[0..4], "RIFF") or !std.mem.eql(u8, bytes[8..12], "WAVE")) return error.NotWav;
    var fmt: ?struct { rate: u32, channels: u16 } = null;
    var pos: usize = 12;
    while (pos + 8 <= bytes.len) {
        const id = bytes[pos..][0..4];
        const size: usize = rd32(bytes, pos + 4);
        const body = pos + 8;
        if (std.mem.eql(u8, id, "fmt ")) {
            if (size < 16 or body + 16 > bytes.len) return error.Truncated;
            const tag = rd16(bytes, body);
            const channels = rd16(bytes, body + 2);
            const rate = rd32(bytes, body + 4);
            const bits = rd16(bytes, body + 14);
            if (tag != 1 or bits != 16) return error.UnsupportedFormat;
            if (channels < 1 or channels > 2) return error.BadChannels;
            if (rate < min_rate or rate > max_rate) return error.BadRate;
            fmt = .{ .rate = rate, .channels = channels };
        } else if (std.mem.eql(u8, id, "data")) {
            const f = fmt orelse return error.UnsupportedFormat; // data before fmt: refuse rather than guess
            if (size > max_data_bytes) return error.TooLarge;
            if (body + size > bytes.len) return error.Truncated;
            const frame_bytes = @as(usize, f.channels) * 2;
            const whole = size - size % frame_bytes;
            if (whole == 0) return error.NoData;
            return .{
                .info = .{ .rate = f.rate, .channels = f.channels, .frames = whole / frame_bytes },
                .data = bytes[body .. body + whole],
            };
        }
        // Chunks are padded to an even size.
        const next = body + size + (size & 1);
        if (next <= pos) return error.Truncated;
        pos = next;
    }
    return if (fmt == null) error.Truncated else error.NoData;
}

/// Reads only the header: format and length, without copying samples.
pub fn inspect(bytes: []const u8) Error!Info {
    return (try locate(bytes)).info;
}

/// Decodes a whole file. Caller owns the result and calls `deinit`.
pub fn parse(gpa: std.mem.Allocator, bytes: []const u8) Error!Clip {
    const loc = try locate(bytes);
    const count = loc.data.len / 2;
    const samples = try gpa.alloc(i16, count);
    for (samples, 0..) |*s, i| s.* = std.mem.readInt(i16, loc.data[i * 2 ..][0..2], .little);
    return .{ .info = loc.info, .samples = samples };
}

/// Encodes 16-bit PCM as a canonical 44-byte-header WAV. Caller frees.
pub fn encode(gpa: std.mem.Allocator, rate: u32, channels: u16, samples: []const i16) Error![]u8 {
    if (channels < 1 or channels > 2) return error.BadChannels;
    if (rate < min_rate or rate > max_rate) return error.BadRate;
    if (samples.len == 0 or samples.len % channels != 0) return error.NoData;
    const data_len = samples.len * 2;
    if (data_len > max_data_bytes) return error.TooLarge;
    const out = try gpa.alloc(u8, 44 + data_len);
    @memcpy(out[0..4], "RIFF");
    std.mem.writeInt(u32, out[4..8], @intCast(36 + data_len), .little);
    @memcpy(out[8..16], "WAVEfmt ");
    std.mem.writeInt(u32, out[16..20], 16, .little);
    std.mem.writeInt(u16, out[20..22], 1, .little);
    std.mem.writeInt(u16, out[22..24], channels, .little);
    std.mem.writeInt(u32, out[24..28], rate, .little);
    std.mem.writeInt(u32, out[28..32], rate * channels * 2, .little);
    std.mem.writeInt(u16, out[32..34], channels * 2, .little);
    std.mem.writeInt(u16, out[34..36], 16, .little);
    @memcpy(out[36..40], "data");
    std.mem.writeInt(u32, out[40..44], @intCast(data_len), .little);
    for (samples, 0..) |s, i| std.mem.writeInt(i16, out[44 + i * 2 ..][0..2], s, .little);
    return out;
}

const t = std.testing;

test "encode then parse round-trips samples and format" {
    const src = [_]i16{ 0, 1, -1, 32767, -32768, 1234 };
    const bytes = try encode(t.allocator, 16000, 2, &src);
    defer t.allocator.free(bytes);
    try t.expectEqual(@as(usize, 44 + 12), bytes.len);
    var clip = try parse(t.allocator, bytes);
    defer clip.deinit(t.allocator);
    try t.expectEqual(@as(u32, 16000), clip.info.rate);
    try t.expectEqual(@as(u16, 2), clip.info.channels);
    try t.expectEqual(@as(u64, 3), clip.info.frames);
    try t.expectEqualSlices(i16, &src, clip.samples);
    try t.expectEqual(@as(u64, 0), clip.info.durationMs());
}

test "duration" {
    const src: [8000]i16 = @splat(0);
    const bytes = try encode(t.allocator, 8000, 1, &src);
    defer t.allocator.free(bytes);
    try t.expectEqual(@as(u64, 1000), (try inspect(bytes)).durationMs());
}

test "unknown chunks are skipped, odd sizes padded" {
    const src = [_]i16{ 5, 6 };
    const good = try encode(t.allocator, 8000, 1, &src);
    defer t.allocator.free(good);
    // Insert an odd-sized LIST chunk (3 bytes + 1 pad) between fmt and data.
    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(t.allocator);
    try buf.appendSlice(t.allocator, good[0..36]);
    try buf.appendSlice(t.allocator, "LIST\x03\x00\x00\x00abc\x00");
    try buf.appendSlice(t.allocator, good[36..]);
    var clip = try parse(t.allocator, buf.items);
    defer clip.deinit(t.allocator);
    try t.expectEqualSlices(i16, &src, clip.samples);
}

test "refuses what it does not understand, by name" {
    const src = [_]i16{ 1, 2, 3, 4 };
    const good = try encode(t.allocator, 8000, 1, &src);
    defer t.allocator.free(good);

    try t.expectError(error.NotWav, parse(t.allocator, "hello"));
    try t.expectError(error.NotWav, parse(t.allocator, ""));
    try t.expectError(error.Truncated, parse(t.allocator, good[0 .. good.len - 3]));
    try t.expectError(error.Truncated, parse(t.allocator, good[0..30]));

    var bad = try t.allocator.dupe(u8, good);
    defer t.allocator.free(bad);
    bad[20] = 3; // float format
    try t.expectError(error.UnsupportedFormat, parse(t.allocator, bad));
    bad[20] = 1;
    bad[34] = 24; // 24-bit
    try t.expectError(error.UnsupportedFormat, parse(t.allocator, bad));
    bad[34] = 16;
    bad[22] = 6; // six channels
    try t.expectError(error.BadChannels, parse(t.allocator, bad));
    bad[22] = 1;
    bad[24] = 0;
    bad[25] = 0;
    bad[26] = 0;
    bad[27] = 0; // rate 0
    try t.expectError(error.BadRate, parse(t.allocator, bad));
}

test "data chunk larger than the file, or over the limit, is refused" {
    const src = [_]i16{ 1, 2, 3, 4 };
    const good = try encode(t.allocator, 8000, 1, &src);
    defer t.allocator.free(good);
    var bad = try t.allocator.dupe(u8, good);
    defer t.allocator.free(bad);
    std.mem.writeInt(u32, bad[40..44], 1000, .little);
    try t.expectError(error.Truncated, parse(t.allocator, bad));
    std.mem.writeInt(u32, bad[40..44], 0xFFFF_FFFF, .little);
    try t.expectError(error.TooLarge, parse(t.allocator, bad));
    std.mem.writeInt(u32, bad[40..44], 0, .little);
    try t.expectError(error.NoData, parse(t.allocator, bad));
}

test "data before fmt is refused; encode validates input" {
    try t.expectError(error.UnsupportedFormat, parse(t.allocator, "RIFF\x10\x00\x00\x00WAVEdata\x02\x00\x00\x00\x01\x00"));
    try t.expectError(error.NoData, encode(t.allocator, 8000, 1, &.{}));
    try t.expectError(error.NoData, encode(t.allocator, 8000, 2, &.{ 1, 2, 3 }));
    try t.expectError(error.BadRate, encode(t.allocator, 100, 1, &.{1}));
    try t.expectError(error.BadChannels, encode(t.allocator, 8000, 3, &.{1}));
}

test "no input panics" {
    var prng = std.Random.DefaultPrng.init(7);
    const r = prng.random();
    var buf: [200]u8 = undefined;
    for (0..2000) |_| {
        r.bytes(&buf);
        if (r.boolean()) @memcpy(buf[0..4], "RIFF");
        if (r.boolean()) @memcpy(buf[8..16], "WAVEfmt ");
        const n = r.uintLessThan(usize, buf.len + 1);
        if (parse(t.allocator, buf[0..n])) |*c| {
            var cc = c.*;
            cc.deinit(t.allocator);
        } else |_| {}
    }
}
