# Windows

Status as of 2026-12-15: the command-line tool and all headless code build and pass their tests for Windows (x86_64, `x86_64-windows-gnu`) under Wine, and the GUI (`reio-studio.exe`) builds and starts under Wine. The GUI has also been run once on a Windows 11 virtual machine (see "Real Windows" below); nothing has been tested on physical hardware. Windows is a target by owner decision (`docs/decisions/2026-12-15-windows-target.md`); it is not yet supported or promised.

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

## Getting the Windows download

The release page of the project's repository carries `reio-studio-0.0.2-windows-x86_64.zip`, a pre-release built on Linux (not on Windows). To use it:

1. Unzip the **whole** folder somewhere you can write to (for example your Documents folder). Do not move `reio-studio.exe` out of it: the `.dll` files and the `share` and `lib` folders must stay next to it.
2. Double-click `reio-studio.exe`. No installer, administrator rights or network are needed. Windows may warn about an unknown publisher because the files are not signed; that is expected for this pre-release. No console window opens. Messages the program prints to standard error (for example a failed font copy) are not visible on Windows because there is no console; `--help` and `--version` do print when typed in a command window.
3. To remove the program, delete the folder. Your dictionary, settings and recordings are in `%APPDATA%\reio-studio` and `%LOCALAPPDATA%\reio-studio`, not in the folder.

The folder also contains `etc\fonts` (font configuration the program needs; keep it), `README-WINDOWS.txt` (a short plain-text guide), `fonts\` (the RE_iO Script font to install by hand), `docs\` (this documentation as Markdown text files, readable in Notepad), `licenses\` and `NOTICE`.

## GUI on Windows: what was done and what is still unknown

| Topic | State |
|---|---|
| Build | Cross-compiled on Linux: `zig build -Dtarget=x86_64-windows-gnu` with pkg-config pointed at the unpacked MSYS2 UCRT64 packages (`docs/build.md`, "Building for Windows"). Produces `reio-studio.exe` (about 8 MB before bundling) |
| Starts under Wine 10 | Yes, 2026-12-15: the window "RE_iO Studio: untitled" opens, finds the bundled data (2268 sounds, 566 marked attested) and shows all seven tabs. Wine prints GDK warnings (frame clock, DWM blur, no input method); they come from Wine's emulation |
| Text and font on Windows | At start-up the program writes the font to the cache folder, registers it for the process with fontconfig (`FcConfigAppFontAddFile`), and tells GTK to use its fontconfig text backend (`PANGOCAIRO_BACKEND=fontconfig`, `FONTCONFIG_PATH` and `FONTCONFIG_FILE` set to the `etc\fonts` folder shipped next to the program). Under Wine, 2026-12-15, this showed the real RE_iO glyphs in the Characters tab and clean interface text. Earlier attempts under Wine failed: GDI private registration (`AddFontResourceExW`) was accepted but GTK's default Windows text backend never listed the family (hex placeholder boxes), and that backend also garbled the ordinary letters. Real Windows 11 (virtual machine) also drew the real glyphs with this arrangement. If the glyphs show as boxes, install the font by hand (right-click `fonts\REiO-Script.ttf`, Install), restart, and report it |
| Real Windows | **Tested once, on 2026-12-15, in a Windows 11 virtual machine** (details: `docs/build.md`, verification log). Worked: the window opened with seven tabs and 2268 sounds, no font notice, the Characters tab drew the real glyphs, selection and **Copy character** worked, `reio-cli.exe` printed the expected checksum. Found and fixed (0.0.2): a console window appeared behind the program. Not tested: pasting into other programs, file dialogs, Export, scaling, theme and dark mode, audio (WASAPI), a double-click from Explorer, antivirus/SmartScreen reactions |
| File dialogs, clipboard, theme, dark mode | Provided by GTK; untested |
| Signing and installer | None. The files are unsigned; there is no installer |
| Writes | Only under the folders above and files you choose |

## How to help verify (for a Windows user)

1. Run `reio-cli.exe validate` in a command window; expected output ends `sha256: 65abadabf719e237446d7f86965fef0036fc129e26b4326a60fbe60b42c3fe99`.
2. Double-click `reio-studio.exe` and report, in a note or issue: does the window open; does the Explorer show a "font is not installed" notice; do the glyphs in the **Characters** tab look like RE_iO letters or like boxes or ordinary letters; do Open and Save dialogs work; does **Copy character** paste into Notepad (it will show a box unless the font is installed) and into Word after installing the font; where did the dictionary file appear.
3. If you can, run the **Audio** tab's Record on a real microphone and say whether the level reading moves.

## Known risks to resolve

Console encoding; font registration through the GTK Windows backend; Windows long paths (over 260 characters) in saved files; atomic replace on network or synced folders; GTK runtime packaging (recorded in `NOTICE`; the bundle is unsigned and was assembled on Linux).

## Audio on Windows (not verified)

The audio backend (miniaudio) uses WASAPI on Windows and compiles for the Windows target; its non-GUI tests (WAV, clip manifest, store, null-device playback and recording) pass under Wine. **Not verified:** a real microphone or speaker on Windows, the Windows microphone privacy prompt behaviour, and the GUI itself. Default folders are under `%LOCALAPPDATA%\reio-studio\` (`recordings`, `clips`).
