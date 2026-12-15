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
zig build test --summary all   # 11 headless tests, synthetic fixtures; passed 2026-12-14 with Zig 0.17.1
```

No GUI, CLI, GTK or toml-zig code is built yet.
