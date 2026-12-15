// SPDX-License-Identifier: LGPL-2.1-or-later WITH Simple-Library-Usage-exception
//! RE_iO Studio phonetics core. Must not depend on GTK or any UI toolkit.
pub const csv = @import("csv.zig");
pub const dataset = @import("dataset.zig");

test {
    _ = csv;
    _ = dataset;
}
