# Build prerequisites (milestone 0 observations)

Nothing is built yet: the repository has no `build.zig`. This page records what was
checked on the developer machine on 2026-12-14; it is not a support matrix.

| Item | Observed | How checked |
|---|---|---|
| Zig | 0.17.1 at `~/.zvm/bin/zig` (on `PATH`) | `zig version` |
| GTK4 | 4.22.4 | `pkg-config --modversion gtk4` |
| GLib / Pango | 2.88.0 / 1.57.0 | `pkg-config --modversion` |
| toml-zig | v0.4.0, hash `toml-0.4.0-dDatLG9BBAB97zJ1cEo-fK_yKQU_zLEaIXKvGGBcUvLD` | `zig fetch <release tarball>` |

Dependencies in `build.zig.zon` (toml-zig and pdf-zig v0.14.0, hash `pdf-0.14.0-H1tZ4myiUwBEvKnDuGqZzZ5wj1qbM7qYC8V-iPOVMgnj`, same as DKDE; gobject). The toml-zig entry as pinned:

```zig
.minimum_zig_version = "0.17.1",
.dependencies = .{
    .toml = .{
        .url = "https://github.com/BearzRobotics/toml-zig/releases/download/v0.4.0/toml-0.4.0.tar.gz",
        .hash = "toml-0.4.0-dDatLG9BBAB97zJ1cEo-fK_yKQU_zLEaIXKvGGBcUvLD",
    },
},
```

Offline builds: run `zig fetch` once, then build with the populated package cache.
GTK bindings are undecided; see `docs/decisions/2026-12-14-gtk-bindings.md`.

## Current commands

```text
zig build                      # builds zig-out/bin/reio-studio (first run downloads the gobject bindings; ~40 s compile)
zig-out/bin/reio-studio --help # no display needed
zig-out/bin/reio-studio FILE.csv # opens a window listing the sounds
zig build test --summary all   # core tests (query, transcript, bundled dataset) + config + files tests, synthetic fixtures; passed 2026-12-14 with Zig 0.17.1
```

The GUI is an empty window. The `gobject` GTK4 bindings (same package and hash as DKDE) are a dependency; toml-zig v0.4.0 (hash above) reads the config file. The window was started under X11 (`DISPLAY=:0`) and ran until killed after 5 s; it was not inspected visually, and Wayland, theme switching and keyboard navigation are untested.

The window with `test/fixtures/synthetic/valid.csv`, given both as an operand and via `config.toml` in a temporary `XDG_CONFIG_HOME`, was started under X11 and checked in a screenshot on 2026-12-15: summary line and four rows shown. The invalid fixture and a missing file were started but not inspected visually.

With the real upstream CSV (a copy outside this repository) the window was started on 2026-12-15 under X11 and inspected in screenshots: 2,268 rows listed; typing `bilabial` showed 252 matches; selecting a row filled the detail pane. Without the font a notice appears; with the font made visible through a temporary `FONTCONFIG_FILE` pointing at a scratch copy (nothing installed system-wide) the notice disappeared and a glyph was drawn. Pin was exercised by hand (the comparison line appears). The drop-down filters and the copy buttons were built but not exercised.

2026-12-15: with no arguments the window loaded the bundled dataset (2,268 rows), registered the bundled font by itself and drew the glyph, with no font notice (screenshot, X11). The embedded CSV is also checked by a test (2,268 sounds, 566 attested). The font is registered via fontconfig (`libfontconfig`, linked from the system).

2026-12-15, Transcription tab (X11, driven with xdotool, screenshots): add segment, typing, Insert codes (two glyphs inserted, unknown token kept and reported), Save As to a file (valid JSON, glyph codepoints U+E000/U+E001 verified with Python), Open from a new session ("Opened.", no dataset warning), Find next (selected the matching cell in segment 2), Undo (cleared the typed text as one step). Core tests cover undo/redo, JSON round trip, malformed files and exports; `files.zig` tests cover atomic replace and failed writes. NOT verified: the discard-changes prompt on close/New/Open (the window manager could not be told to close the window by script), Export text/CSV through the dialog, Delete segment and Insert selected sound in the GUI, the dataset-mismatch warning in the GUI (covered by a core test only), Wayland, keyboard-only use.

2026-12-15, PDF export: unit tests (valid PDF opens in pdf-zig, uncovered characters reported with segment/track/codepoint, multi-page wrap incl. a 400-character word, empty transcript). Through the GUI with a demo project and `pdf.font` = DejaVu Sans: a PDF was written; `pdftotext` extracted the title, wrapped text, IPA and labels; `pdffonts` listed embedded subsets of DejaVuSans and REiO-Script-Regular; `pdftoppm` rendered the glyphs. Not verified: other PDF viewers, printing, PDF/A, the failure message in the GUI, a font that forbids embedding.

2026-12-15, Dictionary (SPECS 7.4): core tests cover add/duplicate refusal/update/remove, validation, search, JSON round trip, malformed files (entry number reported), import preview classification, keep-both/replace policies, read-only imported entries and an out-of-memory failure with no leak (42/42 tests pass). In the GUI (X11, xdotool, window-only screenshots, temporary `XDG_DATA_HOME`): a bad pronunciation line was refused with a message and nothing saved; a valid entry was added and appeared in the stored JSON; Import showed the preview (2 new, 1 identical, 1 repeat in file) and "Add new only" added 2 entries marked `[imported]` and left the existing one unchanged; an imported entry showed read-only with Save/Delete disabled. NOT verified in the GUI: Keep both and Replace choices (core tests only), Export through the dialog, Delete, Copy to new, the protected-store path (unreadable/invalid store), reopening the program to reload the store (the load path is the same `fromJson` the tests cover), Wayland, keyboard-only use.

2026-12-15, Sound atlas (SPECS 7.2): core tests (grid totals equal the dataset, per-cell lists equal the counts, voicing filter, bundled data totals 2,268; 45/45 tests pass). GUI (X11, window-only screenshots): the grid renders from the bundled dataset; pressing Stop/Dental listed its 14 sounds with glyphs drawn; selecting a sound filled the detail panel, which lists articulation text, diagram, examples, recordings and citations as "not available". NOT verified: the voicing drop-down in the GUI, keyboard-only use of the grid, screen readers, small window sizes (the grid area scrolls), Wayland. Not built: licensed diagrams, examples, recordings (no such material is bundled).
