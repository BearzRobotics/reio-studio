# Windows

Status as of 2026-12-15: the command-line tool and all headless code build and pass their tests for Windows (x86_64, `x86_64-windows-gnu`) under Wine. The GUI (`reio-studio`) has **not** been built or run on Windows. Windows is a target by owner decision (`docs/decisions/2026-12-15-windows-target.md`); it is not yet supported or promised.

## What was verified, and how

| Item | Result | Method |
|---|---|---|
| `reio-cli.exe` builds | yes | `zig build cli -Dtarget=x86_64-windows-gnu` on Linux |
| `reio-cli.exe` behaves like the Linux binary | yes: same SHA-256 for the bundled table, same listings, JSON, exit statuses 0/1/2/3, stdin conversion | run under Wine 64-bit with a private Wine prefix |
| Headless test suite as Windows binaries | 56 of 56 tests pass (core, CLI, config, atomic file writes, PDF export, path rules) | `zig build test -Dtarget=x86_64-windows-gnu -fwine` |
| Path rules for Windows | unit-tested with a fake environment (APPDATA, LOCALAPPDATA, USERPROFILE fallback, relative and UNC values) | `src/app/paths.zig` tests |

Wine is not Windows. Behaviour on a real Windows machine (console code pages, antivirus interference with atomic renames, long paths, network drives) was not tested.

## File locations on Windows

| What | Path |
|---|---|
| Configuration | `%APPDATA%\reio-studio\config.toml` |
| Dictionary store | `%APPDATA%\reio-studio\dictionary.json` |
| Font copy (disposable) | `%LOCALAPPDATA%\reio-studio\cache\REiO-Script.ttf` |

If `APPDATA` or `LOCALAPPDATA` is missing, empty or relative, `%USERPROFILE%\AppData\Roaming` or `\Local` is used. XDG variables and `HOME` are not used on Windows. In config files use forward slashes or doubled backslashes in TOML strings (`"C:/data/table.csv"`), because a single backslash starts an escape in TOML basic strings.

## Using reio-cli on Windows (expected, partly verified)

    reio-cli.exe validate
    reio-cli.exe list --attested --json

Output is UTF-8 with LF line ends. RE_iO glyphs are private-use characters. The classic console may not decode UTF-8 or draw private-use characters even with the font installed; use `chcp 65001` and a terminal that supports the font, or `--json` and a program that reads UTF-8. This console behaviour was not tested.

## GUI on Windows: what is known and unknown

| Topic | State |
|---|---|
| GTK 4 on Windows | GTK 4 supports Windows natively (Win32 GDK). Which distribution to build against (MSYS2, gvsbuild, vcpkg) is undecided and untested here |
| The `gobject` Zig bindings | Generated from GObject introspection; use on Windows unverified |
| Build | `build.zig` skips fontconfig on Windows and looks for GTK 4 through the usual system-library lookup; a Windows GTK 4 toolchain was not available, so a GUI cross-build was not attempted |
| Bundled font | At start-up the program writes the font to the cache folder and registers it for the process with GDI (`AddFontResourceExW`, private). Whether GTK's Windows text backend then lists "RE_iO Script" is **unconfirmed**. If not, installing the font by hand (right-click the `.ttf`, Install) is the fallback, as in `docs/user/getting-started.md` |
| File dialogs, clipboard, theme, dark mode | Provided by GTK; untested |
| Packaging | Nothing yet: no installer, no bundled GTK runtime. A Windows user needs the GTK 4 runtime DLLs next to the program or on `PATH` |
| Installing next to the user's settings | The program writes only under the folders above and files you choose |

## How to help verify (for a Windows user)

1. Build or obtain `reio-cli.exe` and run `reio-cli.exe validate`; expected output ends `sha256: 65abadabf719e237446d7f86965fef0036fc129e26b4326a60fbe60b42c3fe99`.
2. For the GUI, build with a GTK 4 for Windows and report: does the window open, are glyphs drawn, do open/save dialogs work, where did the dictionary file appear.

## Known risks to resolve

Console encoding; font registration through the GTK Windows backend; Windows long paths (over 260 characters) in saved files; atomic replace on network or synced folders; GTK runtime packaging and its licences (to be recorded in `NOTICE` when bundled).

## Audio on Windows (not verified)

The audio backend (miniaudio) uses WASAPI on Windows and compiles for the Windows target; its non-GUI tests (WAV, clip manifest, store, null-device playback and recording) pass under Wine. **Not verified:** a real microphone or speaker on Windows, the Windows microphone privacy prompt behaviour, and the GUI itself. Default folders are under `%LOCALAPPDATA%\reio-studio\` (`recordings`, `clips`).
