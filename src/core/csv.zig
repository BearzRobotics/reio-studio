// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! Minimal RFC 4180 reader over an in-memory UTF-8 buffer.
//! Fields are copied into the caller's allocator (use an arena); nothing borrows `input`.

const std = @import("std");

pub const Error = error{ InvalidUtf8, UnterminatedQuote, StrayQuote, OutOfMemory };

pub const Location = struct { record: usize = 0 };

pub const Reader = struct {
    input: []const u8,
    pos: usize = 0,
    /// 1-based number of the record most recently returned (or that failed).
    record: usize = 0,

    pub fn init(input: []const u8) Error!Reader {
        if (!std.unicode.utf8ValidateSlice(input)) return error.InvalidUtf8;
        var r: Reader = .{ .input = input };
        // A leading UTF-8 BOM is not data.
        if (std.mem.startsWith(u8, input, "\xEF\xBB\xBF")) r.pos = 3;
        return r;
    }

    /// Next record's fields, or null at end of input. Blank lines are skipped.
    /// Returned slices are allocated from `alloc` and owned by it.
    pub fn next(self: *Reader, alloc: std.mem.Allocator) Error!?[][]const u8 {
        while (self.pos < self.input.len and (self.input[self.pos] == '\n' or self.input[self.pos] == '\r')) self.pos += 1;
        if (self.pos >= self.input.len) return null;
        self.record += 1;

        var fields: std.ArrayList([]const u8) = .empty;
        var buf: std.ArrayList(u8) = .empty;
        while (true) {
            buf.clearRetainingCapacity();
            if (self.pos < self.input.len and self.input[self.pos] == '"') {
                self.pos += 1;
                while (true) {
                    if (self.pos >= self.input.len) return error.UnterminatedQuote;
                    const c = self.input[self.pos];
                    self.pos += 1;
                    if (c == '"') {
                        if (self.pos < self.input.len and self.input[self.pos] == '"') {
                            try buf.append(alloc, '"');
                            self.pos += 1;
                        } else break;
                    } else try buf.append(alloc, c);
                }
                // After a closing quote only a separator or end of record may follow.
                if (self.pos < self.input.len) switch (self.input[self.pos]) {
                    ',', '\n', '\r' => {},
                    else => return error.StrayQuote,
                };
            } else {
                while (self.pos < self.input.len) : (self.pos += 1) {
                    const c = self.input[self.pos];
                    if (c == ',' or c == '\n' or c == '\r') break;
                    if (c == '"') return error.StrayQuote;
                    try buf.append(alloc, c);
                }
            }
            try fields.append(alloc, try alloc.dupe(u8, buf.items));
            if (self.pos < self.input.len and self.input[self.pos] == ',') {
                self.pos += 1;
                continue;
            }
            // End of record: consume CRLF, LF or CR.
            if (self.pos < self.input.len and self.input[self.pos] == '\r') self.pos += 1;
            if (self.pos < self.input.len and self.input[self.pos] == '\n') self.pos += 1;
            return try fields.toOwnedSlice(alloc);
        }
    }
};

test "quoted fields, escaped quotes, CRLF, BOM" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var r = try Reader.init("\xEF\xBB\xBFa,\"b,\"\"c\"\"\",\r\nx,y,z\n");
    const r1 = (try r.next(a)).?;
    try std.testing.expectEqual(@as(usize, 3), r1.len);
    try std.testing.expectEqualStrings("a", r1[0]);
    try std.testing.expectEqualStrings("b,\"c\"", r1[1]);
    try std.testing.expectEqualStrings("", r1[2]);
    const r2 = (try r.next(a)).?;
    try std.testing.expectEqualStrings("z", r2[2]);
    try std.testing.expect((try r.next(a)) == null);
}

test "malformed input" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectError(error.InvalidUtf8, Reader.init("a\xff"));
    var r = try Reader.init("\"abc");
    try std.testing.expectError(error.UnterminatedQuote, r.next(arena.allocator()));
    var r2 = try Reader.init("a\"b");
    try std.testing.expectError(error.StrayQuote, r2.next(arena.allocator()));
    var r3 = try Reader.init("\"a\"b");
    try std.testing.expectError(error.StrayQuote, r3.next(arena.allocator()));
}
