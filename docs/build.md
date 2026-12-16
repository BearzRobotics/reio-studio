# Build, test, install

This page records what was observed on the developer machine (2026-12-14 and 2026-12-15). It is not a support matrix. Results of verification runs are in the log at the end; untested things are listed there as untested.

## Toolchain and system libraries

| Item | Observed | How checked |
|---|---|---|
| Zig | 0.17.1 (`~/.zvm/bin/zig`, on `PATH`); `build.zig.zon` requires at least 0.17.1 | `zig version` |
| GTK4 | 4.22.4 | `pkg-config --modversion gtk4` |
| GLib / Pango | 2.88.0 / 1.57.0 | `pkg-config --modversion` |
| fontconfig | system library, linked as `fontconfig` (registers the bundled font for the process) | `build.zig` |
| OS | Linux 7.0 (x86_64), X11 session | `uname` |

Install the GTK4 and fontconfig development packages with your distribution's package manager so `pkg-config` finds `gtk4` and `fontconfig`. The package names differ per distribution and were not checked here.

## Dependencies (Zig packages, pinned by hash in `build.zig.zon`)

| Name | Version | Used for | Hash |
|---|---|---|---|
| toml | toml-zig v0.4.0 | `config.toml` | `toml-0.4.0-dDatLG9BBAB97zJ1cEo-fK_yKQU_zLEaIXKvGGBcUvLD` |
| pdf | pdf-zig v0.14.0 | PDF export | `pdf-0.14.0-H1tZ4myiUwBEvKnDuGqZzZ5wj1qbM7qYC8V-iPOVMgnj` |
| gobject | gobject 0.3.2 (GTK4 bindings; same package and hash as DKDE) | GUI | `gobject-0.3.2-Skun7LuIogBbEh-6WrLeEzMaRCnOMB3eOf__RaPYSMCZ` |

Vendored C code (not a Zig package): `third_party/miniaudio/miniaudio.h`, miniaudio v0.11.26, unmodified, sha256 `6b376c7fbb1352ba1e0e432ab66069b335ea9405e45cb6c30b97ef0f3c9c3e0e` (`third_party/miniaudio/PROVENANCE.md`), with our wrapper `third_party/audio/ra.c`. The GUI executable therefore links libc and needs a C compiler (Zig's own); the core and `reio-cli` do not. At run time miniaudio loads the system sound libraries (PulseAudio, ALSA or JACK on Linux, WASAPI on Windows); no extra development package is needed to build.

Licences and notices: `NOTICE`. The decisions are in `docs/decisions/`.

## Build

```text
zig build                       builds zig-out/bin/reio-studio (first run fetches the packages above;
                                about 40 s to compile on the developer machine)
zig build test --summary all    runs the headless tests (core, config, files, pdf_export)
zig-out/bin/reio-studio --help  prints usage; needs no display
zig-out/bin/reio-cli --help     the command-line tool; needs no display and no GTK
```

The tests use synthetic fixtures (`test/fixtures/synthetic/`) and the bundled data in `data/reio-script/`. They need no display and no network once packages are fetched.

## Offline builds

Fetched packages are stored in the local package directory (`zig-pkg/` in the repository, ignored by git) and in Zig's global cache. A build with those populated does not need the network. This was observed (rebuilds after the first fetch ran without fetching) but a build with networking disabled was not tested.

## Running GUI checks without touching your desktop

GUI checks are run on a private virtual display, never on a real session (a real display would have its mouse and keyboard taken over by `xdotool`):

```text
Xvfb :97 -screen 0 1280x900x24 -nolisten tcp &
DISPLAY=:97 zig-out/bin/reio-studio &
DISPLAY=:97 xdotool ...        DISPLAY=:97 import -window WINDOW-ID shot.png
```

Set `DISPLAY` on every command. Software rendering prints harmless Mesa/EGL warnings. Entries in the log below dated before 2026-12-15 evening were made on a real X11 session; everything from the Practice tab on used Xvfb.

## Building for Windows

Two builds, both made on Linux:

```text
zig build cli -Dtarget=x86_64-windows-gnu          reio-cli.exe only; needs no GTK
zig build test -Dtarget=x86_64-windows-gnu -fwine  headless tests as Windows binaries under Wine
```

The full GUI build needs the Windows GTK 4 libraries. They come from MSYS2's UCRT64 repository, fetched by a script that needs only Python 3, `zstd` and `tar` and downloads over HTTPS from `mirror.msys2.org`:

```text
python3 -I tools/windows/fetch-gtk.py fetch  WORK      download the files named in tools/windows/gtk-packages.lock,
                                                       check each SHA-256, unpack to WORK/sysroot/ucrt64
export PKG_CONFIG_SYSROOT_DIR=WORK/sysroot
export PKG_CONFIG_LIBDIR=$PKG_CONFIG_SYSROOT_DIR/ucrt64/lib/pkgconfig:$PKG_CONFIG_SYSROOT_DIR/ucrt64/share/pkgconfig
zig build -Dtarget=x86_64-windows-gnu -Doptimize=ReleaseSafe --prefix OUT
python3 -I tools/windows/package.py WORK/sysroot/ucrt64 OUT/bin DIST   assemble the folder to zip
```

Notes. `fetch-gtk.py resolve WORK` re-resolves the newest versions and rewrites the lock file; do that only to update deliberately and review the lock diff. The script gives each MinGW import library `libNAME.dll.a` an alias `NAME.lib` in WORK, because Zig's linker looks for that name; it changes nothing outside WORK. The MSYS2 package database is not signature-checked by the script; the per-file hashes only protect an already-locked file name. `package.py` finds the DLLs to ship by reading the import tables of the two executables and the image loaders, so it ships exactly what is needed; a warning lists any imported DLL that is neither a Windows system library nor in the runtime. It needs a host `glib-compile-schemas` and, for the pixbuf loader cache, `--query-loaders "wine64 {exe}"` (Wine) or a Windows machine. Zip DIST to make the download. See `docs/windows.md` for what has been verified.

The build is verified to link and start under Wine; it has not been run on real Windows.

## Releases

Version numbers come from `build.zig.zon` and the `version` constants in `src/ui/main.zig` and `src/cli/cli.zig`; keep the three equal. To make the two downloads, as done for 0.0.1 and 0.0.2:

```text
tools/linux/package.sh OUT                  OUT/reio-studio-VERSION-linux-ARCH.tar.gz (needs system GTK 4 to run)
fetch + build + package.py as above, then   (cd DIST/.. && zip -r reio-studio-VERSION-windows-x86_64.zip DIST-folder)
```

Then publish with `git tag -a vVERSION`, `git push origin main vVERSION` and a release that attaches both files and their `sha256sum` output. A release is marked pre-release until the Windows build has been checked on real Windows.

## Installation and packaging

`zig build --prefix PREFIX` installs the programs and their support files (not on Windows; the Windows folder is assembled by `tools/windows/package.py`). Use `~/.local` for one user or `/usr/local` or a package staging directory for everyone. No root is needed for `~/.local`, and nothing is written outside PREFIX.

| Installed file | Purpose |
|---|---|
| `bin/reio-studio`, `bin/reio-cli` | The programs |
| `share/applications/io.github.BearzRobotics.ReioStudio.desktop` | Menu entry (validated with `desktop-file-validate`). The file name equals the program's application id, so the window gets the right icon on Wayland |
| `share/metainfo/io.github.BearzRobotics.ReioStudio.metainfo.xml` | AppStream description (validated with `appstreamcli validate --no-net`) |
| `share/icons/hicolor/{16..256}x{16..256}/apps/reio-studio.png`, `scalable/apps/reio-studio.svg` | Program icon, drawn from the first glyph (`U+E000`) of the bundled font by `tools/icon/make-icon.py`; a placeholder until the script's designer chooses |
| `share/doc/reio-studio/` | The whole `docs/` tree, plain text, for offline help |
| `share/reio-studio/help/NAME.N.md` | The seven manual pages as Markdown (the master copies) |

Manual pages come in three forms, chosen at install time so that no distribution is forced to carry what it cannot use:

```text
zig build --prefix P                       Markdown manuals in share/reio-studio/help only (always)
zig build --prefix P -Dman-markdown=true   also share/man/manN/NAME.N.md, where dkman finds them
zig build --prefix P -Dman-roff=true       also real roff man(7) pages in share/man/manN/
```

Plain `man` (man-db) prints "ignoring bogus filename" warnings for `.md` files inside its directories, which is why Markdown goes into the man tree only on request; a FenrirOS package turns `man-markdown` on. `man-roff` converts the Markdown with `tools/man/md2man.py` (needs `python3`; nothing else does), supporting exactly the constructs the pages use. The converted pages render under `man` and `groff`; a few wide tables produce harmless "cannot break line" notes from groff. The roff pages are generated, never committed; the Markdown stays the master.

After installing icons or the desktop entry some desktops need `gtk-update-icon-cache -f PREFIX/share/icons/hicolor` and `update-desktop-database PREFIX/share/applications`; packages normally do this in a post-install step. Uninstall by deleting the files above; user data (configuration, dictionary, recordings) lives under the user's XDG or `%APPDATA%` folders and is never part of an installation. The Linux tarball (`tools/linux/package.sh`) is an install tree: copy `bin` and `share` over a prefix. No distribution package (deb, rpm, Flatpak) and no package smoke test (SPECS section 9) exist yet.

## Verification log (dated observations)

2026-12-14: the first (empty) window was started under X11 and ran until killed after 5 s; it was not inspected. Later entries supersede it. Test counts: `zig build test` passed on 2026-12-15 with Zig 0.17.1 (45 core tests plus config, files and pdf_export tests).

The window with `test/fixtures/synthetic/valid.csv`, given both as an operand and via `config.toml` in a temporary `XDG_CONFIG_HOME`, was started under X11 and checked in a screenshot on 2026-12-15: summary line and four rows shown. The invalid fixture and a missing file were started but not inspected visually.

With the real upstream CSV (a copy outside this repository) the window was started on 2026-12-15 under X11 and inspected in screenshots: 2,268 rows listed; typing `bilabial` showed 252 matches; selecting a row filled the detail pane. Without the font a notice appears; with the font made visible through a temporary `FONTCONFIG_FILE` pointing at a scratch copy (nothing installed system-wide) the notice disappeared and a glyph was drawn. Pin was exercised by hand (the comparison line appears). The drop-down filters and the copy buttons were built but not exercised.

2026-12-15: with no arguments the window loaded the bundled dataset (2,268 rows), registered the bundled font by itself and drew the glyph, with no font notice (screenshot, X11). The embedded CSV is also checked by a test (2,268 sounds, 566 attested). The font is registered via fontconfig (`libfontconfig`, linked from the system).

2026-12-15, Transcription tab (X11, driven with xdotool, screenshots): add segment, typing, Insert codes (two glyphs inserted, unknown token kept and reported), Save As to a file (valid JSON, glyph codepoints U+E000/U+E001 verified with Python), Open from a new session ("Opened.", no dataset warning), Find next (selected the matching cell in segment 2), Undo (cleared the typed text as one step). Core tests cover undo/redo, JSON round trip, malformed files and exports; `files.zig` tests cover atomic replace and failed writes. NOT verified: the discard-changes prompt on close/New/Open (the window manager could not be told to close the window by script), Export text/CSV through the dialog, Delete segment and Insert selected sound in the GUI, the dataset-mismatch warning in the GUI (covered by a core test only), Wayland, keyboard-only use.

2026-12-15, PDF export: unit tests (valid PDF opens in pdf-zig, uncovered characters reported with segment/track/codepoint, multi-page wrap incl. a 400-character word, empty transcript). Through the GUI with a demo project and `pdf.font` = DejaVu Sans: a PDF was written; `pdftotext` extracted the title, wrapped text, IPA and labels; `pdffonts` listed embedded subsets of DejaVuSans and REiO-Script-Regular; `pdftoppm` rendered the glyphs. Not verified: other PDF viewers, printing, PDF/A, the failure message in the GUI, a font that forbids embedding.

2026-12-15, Dictionary (SPECS 7.4): core tests cover add/duplicate refusal/update/remove, validation, search, JSON round trip, malformed files (entry number reported), import preview classification, keep-both/replace policies, read-only imported entries and an out-of-memory failure with no leak (42/42 tests pass). In the GUI (X11, xdotool, window-only screenshots, temporary `XDG_DATA_HOME`): a bad pronunciation line was refused with a message and nothing saved; a valid entry was added and appeared in the stored JSON; Import showed the preview (2 new, 1 identical, 1 repeat in file) and "Add new only" added 2 entries marked `[imported]` and left the existing one unchanged; an imported entry showed read-only with Save/Delete disabled. NOT verified in the GUI: Keep both and Replace choices (core tests only), Export through the dialog, Delete, Copy to new, the protected-store path (unreadable/invalid store), reopening the program to reload the store (the load path is the same `fromJson` the tests cover), Wayland, keyboard-only use.

2026-12-15, Sound atlas (SPECS 7.2): core tests (grid totals equal the dataset, per-cell lists equal the counts, voicing filter, bundled data totals 2,268; 45/45 tests pass). GUI (X11, window-only screenshots): the grid renders from the bundled dataset; pressing Stop/Dental listed its 14 sounds with glyphs drawn; selecting a sound filled the detail panel, which lists articulation text, diagram, examples, recordings and citations as "not available". NOT verified: the voicing drop-down in the GUI, keyboard-only use of the grid, screen readers, small window sizes (the grid area scrolls), Wayland. Not built: licensed diagrams, examples, recordings (no such material is bundled).

2026-12-15, documentation audit against `ai/DOCUMENTATION.md`: rewrote `architecture.md` and the top of this page (both were stale); added `docs/data/` schema, review-workflow, mapping-limitations, migration and asset-permissions pages; added user glossary, theming, troubleshooting and index pages; rewrote `reio-studio(1)` to the template and added `reio-studio-config(5)` and `reio-studio(7)`; completed `reio-transcript(5)` and `reio-dictionary(5)`. Verified: help and version output and exit statuses (0 and 2) against the manpage; the config-file example command; a script confirmed that every repository path and manual-page cross-reference in the docs exists (remaining misses are paths in the upstream and DKDE repositories and the template's own placeholders); the two format examples are real fixtures parsed by the test suite (47/47 pass). Measured once: about 181 MB resident, 25 threads, 14 descriptors (debug build); a second launch exits 0 and the first window stays; SIGINT, SIGTERM and SIGHUP each terminate the process. NOT verified: Wayland, keyboard-only use, GTK_THEME and live theme switching, the 8 MiB read limit message, release-build resource use, offline build with networking disabled, links outside the repository.

2026-12-15, reio-cli: 6 headless tests drive `cli.run` (help and version on stdout only; ten usage-error shapes exit 2 with empty stdout; validate on the bundled table; an invalid table exits 1 naming the record; list, show and convert on the synthetic fixture including the partial status 3). By hand against the built binary: version and help (all lines at most 80 columns), validate, list with filters (`bilabial` search gave 252, matching the GUI), show by typing code and by `U+E000`, JSON output parsed with Python (2,268 items, documented keys), convert from arguments and from standard input, exit statuses 0, 1, 2 and 3, a bad config file (status 1), `--` handling, last-one-wins for a repeated option. Measured: `list` about 0.02 s and 10 MB resident. NOT verified: Wayland (n/a), very large tables, a table on a slow filesystem, non-UTF-8 terminals, `reio-cli` under a locale other than the developer's.

2026-12-15, Windows: `zig build cli -Dtarget=x86_64-windows-gnu` produced `reio-cli.exe`; under Wine (private prefix) it printed the same checksum, listings, JSON and exit statuses 0, 1, 2 and 3 as on Linux. `zig build test -Dtarget=x86_64-windows-gnu -fwine`: 56/56 passed. Linux `zig build test`: passed after the same changes (paths module, removal of libc calls, portable argument handling). NOT verified: real Windows, the GUI on Windows, font registration through GDI, console UTF-8 output.

2026-12-15, Practice (SPECS 7.5, text part): 6 core tests (identify gives four distinct glyph options with exactly one correct; compare pairs differ in exactly the named property; construct accepts exactly the sounds with those properties and trims whitespace; same seed gives the same question; attested-only; tiny tables report `TooFewSounds`); 53/53 tests passed at that point. GUI on Xvfb (`:97`, hidden): all three exercises rendered with glyphs drawn; a wrong glyph answer showed "Not quite"; Show answer revealed the explanation; Compare showed sound B's glyph and three property buttons; typing `zzz` was rejected and `d231` (the expected code, obtained independently with `reio-cli list`) was accepted with the explanation; the first-try counter stayed 0 after a wrong first answer. NOT verified: the attested-only checkbox in the GUI, keyboard-only use, small windows, Wayland, Windows.

2026-12-15, GUI verification gaps closed on a hidden display (Xvfb `:97`, no session bus, `GDK_BACKEND=x11`, `GTK_USE_PORTAL=0`; a first Export attempt without the bus unset went through the desktop portal, so a file chooser opened on the real session; fixed and now documented above): (1) unsaved-changes prompt: closing the window with an edited transcript shows "Discard unsaved changes?" with Cancel and Discard changes; Cancel keeps the window and text, Discard exits; New while modified shows the same prompt and Discard clears the transcript (title loses the `*`). (2) Export text and Export CSV through the file dialog wrote byte-exact files (`Text: alpha line` / `IPA: ipa-text`; header `text,ipa,reio,note` and quoted fields) and the status line named the PUA font requirement. (3) Export PDF with U+0101 in a note: nothing written, message names segment 1, the Note field and U+0101 and the `pdf.font` setting. (4) Delete segment then Undo restored the row, Redo became enabled. (5) Keyboard: Ctrl+Page Down/Up switch tabs; Tab moves through the Dictionary fields. Finding: Tab inside a multi-line box inserts a tab character, so only Ctrl+Tab leaves it; not yet changed. Finding: the PDF message names `~/.config/...`, wrong on Windows; not yet changed. NOT verified: Open dialog, Dictionary Import/Export dialogs, Save As overwrite behaviour, Wayland, screen readers, full keyboard-only workflow end to end.

2026-12-15, both defects from the previous entry fixed: multi-line boxes in the Dictionary tab no longer accept Tab characters (verified on the hidden display: Tab from Pronunciations moved focus to Gloss); the PDF-export error and the start-up help/no-dataset messages now say "the configuration file (see reio-studio-config(5))" instead of a Linux-only path. Help text re-checked at 80 columns or less. Not changed: the Transcription tab's per-segment fields are single-line, so they were never affected.

2026-12-15, Audio (SPECS 7.5, second half): new tests: `wav` (round trip, chunk skipping, named refusals, size limits, 2000 random inputs must not panic), `clips` (provenance rules, ids and paths, JSON round trip, load errors, checksum, documentation example), `audio` (null-device playback to the end, null-device recording with length cap, bad arguments), `recordings` (save/reopen/load/delete, damaged manifest left untouched, reference import with tampering detected), config `[audio]` (every allowed rate, errors) and paths. Native: `zig build test` 17/17 steps, 72 core tests pass. `zig build test -Dtarget=x86_64-windows-gnu -fwine`: 84/84 passed (audio module cross-compiled with miniaudio for Windows, null device only). GUI on Xvfb (`:97`, isolated, `REIO_STUDIO_AUDIO=null`): Audio tab renders; Record showed "RECORDING 0:02" and the window title "Recording - RE_iO Studio", Stop saved a 2.3 s WAV (206 432 bytes at 44.1 kHz) and a manifest entry linked to U+E000 as unreviewed with a correct UTC time; reopening the program listed it with details; Play showed "Playing..." then "Finished playing."; Delete asked, Cancel kept both files, Delete removed the file and the entry; adding a clip without a licence was refused with a message and wrote nothing; with a licence it was stored with the SHA-256 of the original file (verified with `sha256sum`) and played; after one byte of the stored file was changed, Play was refused ("no longer matches the checksum"). Defects found and fixed during this run: a panic in the details panel (formatting a writer's buffer into itself), the add-clip form making the window 900 px tall (now scrolls), and the message line hidden below the form (moved above the list). NOT verified: real microphone and speakers (the silent test device only; the level meter was never seen moving), PulseAudio/PipeWire/ALSA behaviour, a refused-permission microphone, the length-limit auto-stop in the GUI, closing the window while recording, Wayland, keyboard-only use of the new tab, screen readers, Windows (GUI, WASAPI), recordings above a few seconds, and any real-world clip (only a synthetic tone was added).

2026-12-15, first run on real hardware (by the owner, a Logitech C920 microphone through PipeWire): a recording was made and saved (8.25 s, 44.1 kHz mono, peak 31610 of 32767, SHA-256 recorded), so capture and saving work on real hardware. Reported: the level meter did not move, and closing the window while recording printed Gtk-CRITICAL assertions (widgets used after destruction) and, in debug builds, two small leak reports from `atlas_view.zig`. Fixed and checked on Xvfb: (1) shutdown no longer touches widgets (a `destroy` handler stops the 50 ms timer; `deinit` saves a running recording without any widget access; the sound link is captured when Record is pressed); closing mid-recording now prints nothing on standard error and the recording is saved; (2) the atlas voicing-dropdown strings no longer leak. Level meter: cause NOT established. The meter was never seen moving on real input, only checked with the silent test device. It now takes the peak from the samples actually read (`peakOf`, tested) and also shows the level as text ("level 37%"), so a missing bar is distinguishable from missing signal. Needs a retest on the real microphone.

2026-12-15, Characters tab and Windows GUI build: new view `src/ui/charmap_view.zig` (no new unit tests: it is GTK code; the search it uses is `query.search`, already tested). GUI on Xvfb (`:97`, isolated): the Characters tab drew all 2268 glyphs with the real font; typing `U+E01` left "Showing 16 of 2268 glyphs"; selecting a glyph showed `U+E004 · typing code a511 · Labial-apical / Semi-nasal / voiced ... attested per upstream`; double-clicking two glyphs put them in the Copy box; **Copy all** followed by paste into the search box reproduced the two characters. Defect found and fixed in the same run: the detail line kept the previous glyph's text after a new search. Windows: `reio-studio.exe` cross-built (ReleaseSafe) against the locked MSYS2 UCRT64 packages and packaged (61 DLLs, 5 image loaders); `zig build test -Dtarget=x86_64-windows-gnu -fwine` 77/77 passed; under Wine 10 `reio-cli.exe validate` printed the expected checksum, `reio-studio.exe --version` printed 0.0.1, and the window opened with seven tabs and 2268 sounds. Three attempts to get the font drawn on Wine: GDI private registration (rejected by GTK's Windows text backend: placeholder boxes), fontconfig backend selected with `SetEnvironmentVariableW` (not seen by the libraries: C runtime environment copy), and finally `_putenv_s` plus `FONTCONFIG_PATH`/`FONTCONFIG_FILE` pointing at the shipped `etc\fonts` (real glyphs drawn). NOT verified: real Windows (window, dialogs, clipboard, scaling, theme), keyboard-only use of the Characters tab, Wayland, screen readers, the audio tab on Windows, installing the font on Windows and pasting into other programs.

2026-12-15, real Windows (a Windows 11 virtual machine, build 26200, driven over OpenSSH and, for the window, by keyboard and virtual mouse from the host): the 0.0.1 zip unpacked and `reio-cli.exe validate` printed 2268 sounds, 566 attested and the expected checksum; `reio-studio.exe --version` printed 0.0.1 (all DLLs resolved). The window opened with seven tabs and 2268 sounds and **no** font notice; the Characters tab drew the real RE_iO glyphs (fontconfig registration works on real Windows); selecting a glyph showed its tooltip `U+E001 a211`, a large drawing and its details; **Copy character** reported "Copied the character." Defect found: the GUI executable was a console program, so a black console window opened behind the program. Fixed in 0.0.2: the Windows GUI is built for the Windows subsystem (`exe.subsystem = .windows`), and `--help`/`--version` attach to the parent console (verified in an interactive command window: usage text printed; `--version` through a pipe printed too). Launched through a scheduled task in the console session, the 0.0.2 program opened with no console window. NOT verified on Windows: pasting the copied character into another program (a notification took the focus before Notepad opened), the Copy box, Transcription/Open/Save dialogs, Export, the Audio tab and WASAPI, high-DPI, dark mode, installing the font from the zip, a double-click from Explorer (a scheduled task was used), antivirus or SmartScreen reactions, stderr diagnostics (the GUI build has no console, so messages such as "cannot write the font copy" are not visible on Windows).

2026-12-15, installation files, manuals, icon, translation loader: `zig build --prefix P` installs the programs, the desktop entry, AppStream metadata, icons (SVG and PNG 16 to 256), the documentation tree and the Markdown manuals; `-Dman-markdown=true` adds them to `share/man/manN/`, `-Dman-roff=true` adds roff pages (checked: 0, 7 and 7 files in `share/man` for the default, markdown and roff modes). `desktop-file-validate` passes with no hint; `appstreamcli validate --no-net` passes (one pedantic note). All seven pages convert to roff and render under `man -l`; `groff -ww` reports only harmless "cannot break line/adjust" notes from wide tables; plain `man` prints "ignoring bogus filename" for `.md` files in a man directory (the reason they are not installed there by default); `dkman -l` renders the Markdown. The Linux tarball built by `tools/linux/package.sh` unpacked and ran (`--version`) with the desktop file valid. The Windows build with the embedded `.ico` compiled (the executable grew by about 290 KB); the icon was not looked at in Explorer. `zig build test` and `zig build test -Dtarget=x86_64-windows-gnu -fwine` pass, including the new `i18n` tests. The GUI starts on the hidden display after the application-id change and the i18n start-up call (window class `reio-studio`). NOT verified: the icon in any desktop menu, task switcher or Explorer; installation by a package manager; `dkman` finding pages through `man-markdown` by name (only opened by path); the Windows language detection; no translation catalog exists to load.

2026-12-15, translation support complete, release 0.0.3: all interface strings of the seven tabs (347 messages in `po/reio-studio.pot`) go through `tr()` and the `{name}` formatter; `tools/i18n.py` (adapted from DKDE) extracts and compiles. Checked: `zig build test` natively and `-Dtarget=x86_64-windows-gnu -fwine` (10 test groups pass, including the new `fmt` tests); a throwaway pseudo-locale (every message wrapped in « », kept in the scratch area, never committed) loaded on Linux (Xvfb) and showed translated tab names, dropdowns, buttons and filled placeholders ("Showing 2268 of 2268 sounds"); with no catalog, the Explorer window is pixel-identical to the pre-change screenshot except for one hovered row, and the other six tabs show English with no stray `{placeholder}` text; the Windows build under Wine found `locale\qq\LC_MESSAGES\reio-studio.mo` beside the exe and translated the title bar. The Windows zip (0.0.3) built and `reio-cli.exe`/`reio-studio.exe --version` and `validate` (checksum `65abadab...`) ran under Wine. NOT verified: any real translation (none exists); Windows language auto-detection on a real Windows machine; the 0.0.3 zip on the real Windows 11 virtual machine (0.0.2 was tested there; the machine was shut down); layout with long translations (buffers were doubled, widgets were not re-checked); the Explorer "attested" and other strings behind dialogs and error paths (not all message paths were triggered); command-line and standard-error text is deliberately untranslated.
