# 2026-12-15 Windows is a target

Status: accepted on the owner's instruction ("at some point we need to make this work on Windows too"; a family member who uses the program runs Windows).

- `ai/SPECS.md` section 2 calls Windows a future portability target, "not promised support". The owner has now asked for it. SPECS is the owner's file and was not edited; this record supersedes that sentence for planning. Linux (Wayland, X11) stays the primary tested platform.
- GTK 4 runs natively on Windows through its Win32 GDK backend, so the GUI stays GTK4 and Zig; no second toolkit.
- Rules adopted now, so new code is portable by default: no direct libc calls (use `std.Io`); arguments through `std.process.Args.toSlice`; file locations only through `src/app/paths.zig` (XDG on Linux, `%APPDATA%`/`%LOCALAPPDATA%` on Windows); no POSIX-only path handling outside that module; platform-specific code is isolated and marked "not verified" until it is run on the platform.
- Alternatives considered: waiting until after the remaining features (rejected: porting cost grows with every `std.c` call and hard-coded path); a separate Windows-only front end (rejected: duplicates the GUI).
- Consequences: the headless parts (core, CLI, config, files, PDF export, paths) are built and tested for Windows now, using cross-compilation and Wine. The GUI cannot be built or run in this repository's environment (no GTK 4 for Windows available), so GUI support on Windows is **unverified** until someone builds it on Windows. Details and open questions: `docs/windows.md`.
