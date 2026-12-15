# Build prerequisites (milestone 0 observations)

Nothing is built yet: the repository has no `build.zig`. This page records what was
checked on the developer machine on 2026-12-14; it is not a support matrix.

| Item | Observed | How checked |
|---|---|---|
| Zig | 0.17.1 at `~/.zvm/bin/zig` (on `PATH`) | `zig version` |
| GTK4 | 4.22.4 | `pkg-config --modversion gtk4` |
| GLib / Pango | 2.88.0 / 1.57.0 | `pkg-config --modversion` |
| toml-zig | v0.4.0, hash `toml-0.4.0-dDatLG9BBAB97zJ1cEo-fK_yKQU_zLEaIXKvGGBcUvLD` | `zig fetch <release tarball>` |

Planned `build.zig.zon` entry (not yet created):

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
zig build test --summary all   # 19 core tests (incl. query and the bundled dataset) + 3 config tests, synthetic fixtures; passed 2026-12-14 with Zig 0.17.1
```

The GUI is an empty window. The `gobject` GTK4 bindings (same package and hash as DKDE) are a dependency; toml-zig v0.4.0 (hash above) reads the config file. The window was started under X11 (`DISPLAY=:0`) and ran until killed after 5 s; it was not inspected visually, and Wayland, theme switching and keyboard navigation are untested.

The window with `test/fixtures/synthetic/valid.csv`, given both as an operand and via `config.toml` in a temporary `XDG_CONFIG_HOME`, was started under X11 and checked in a screenshot on 2026-12-15: summary line and four rows shown. The invalid fixture and a missing file were started but not inspected visually.

With the real upstream CSV (a copy outside this repository) the window was started on 2026-12-15 under X11 and inspected in screenshots: 2,268 rows listed; typing `bilabial` showed 252 matches; selecting a row filled the detail pane. Without the font a notice appears; with the font made visible through a temporary `FONTCONFIG_FILE` pointing at a scratch copy (nothing installed system-wide) the notice disappeared and a glyph was drawn. Pin was exercised by hand (the comparison line appears). The drop-down filters and the copy buttons were built but not exercised.

2026-12-15: with no arguments the window loaded the bundled dataset (2,268 rows), registered the bundled font by itself and drew the glyph, with no font notice (screenshot, X11). The embedded CSV is also checked by a test (2,268 sounds, 566 attested). The font is registered via fontconfig (`libfontconfig`, linked from the system).
