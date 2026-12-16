// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! RE_iO Studio phonetics core. Must not depend on GTK or any UI toolkit.
pub const atlas = @import("atlas.zig");
pub const csv = @import("csv.zig");
pub const dataset = @import("dataset.zig");
pub const dictionary = @import("dictionary.zig");
pub const practice = @import("practice.zig");
pub const wav = @import("wav.zig");
pub const clips = @import("clips.zig");
pub const query = @import("query.zig");
pub const transcript = @import("transcript.zig");

test {
    _ = atlas;
    _ = csv;
    _ = dataset;
    _ = dictionary;
    _ = practice;
    _ = wav;
    _ = clips;
    _ = query;
    _ = transcript;
}
