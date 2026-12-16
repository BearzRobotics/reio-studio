# Handoff

State of RE_iO Studio as of 2026-12-15 (release 0.0.3), for whoever continues (human or agent). Read `ai/AGENT.md`, `ai/SPECS.md` and `ai/DOCUMENTATION.md` first; this page is what they do not say. Describe actual behaviour; it does not promise anything.

## What exists

Zig 0.17.1 and GTK 4 (the `gobject` bindings, same package as DKDE). Public repository `https://github.com/BearzRobotics/reio-studio`, branch `main`. Released (all pre-releases, each with a Linux tarball and a Windows zip): `v0.0.1` (superseded: console window on Windows), `v0.0.2`, and `v0.0.3` (desktop entry, icon, manual pages, translation support). `dkbuild` was told about each from 0.0.2 on.

| Part | Where | State |
|---|---|---|
| Core library (GTK-free, no I/O; LGPL) | `src/core/` | CSV import, dataset, query, transcript, dictionary, atlas, practice, WAV, clip manifest. Headless tests |
| App layer (GPL) | `src/app/` | config, paths, atomic files, PDF export, audio, recordings, i18n loader and `{name}` formatter |
| GUI | `src/ui/` | Tabs: Explorer, Transcription, Atlas, Characters, Practice, Audio, Dictionary |
| CLI | `src/cli/` | `reio-cli`: validate, list, show, convert; text and JSON |
| Docs | `docs/` | user guide, manpages (Markdown masters), data, decisions, build, windows, this page |
| Tools | `tools/` | `windows/` (fetch GTK runtime, package zip), `linux/package.sh`, `man/md2man.py`, `icon/make-icon.py` |

Architecture and module boundaries: `docs/architecture.md`. Decisions with reasons: `docs/decisions/`. The verification log (what was tested, how, and what was NOT) is at the end of `docs/build.md`; keep adding dated entries, including the "NOT verified" lists.

## Build, test, install

```text
zig build                                     both programs into zig-out/bin
zig build test                                headless tests (native)
zig build test -Dtarget=x86_64-windows-gnu -fwine   same as Windows binaries under Wine
zig build --prefix P [-Dman-markdown=true] [-Dman-roff=true]   install (docs/build.md)
python3 tools/i18n.py extract                 refresh po/reio-studio.pot after changing any tr() text
```

Zig 0.17.1 quirks that cost time: `**` array repeat does not lex (use `@splat`); a test block must reference each module (`_ = mod;`) or its tests silently do not run; do not `@import` a file by path in a module that also receives it as a named module; formatting a fixed buffer back into itself panics; use `/usr/bin/grep` where `grep` is ugrep. Never touch GTK widgets from worker threads; audio threads never call into Zig or GTK.

## Testing the GUI without taking over the desktop (hard rule)

All GUI checks run on a private virtual display, never the user's real one. Xvfb on `:97` with the isolation in `docs/build.md` ("Running GUI checks without touching your desktop"): no session bus (desktop portals otherwise open dialogs on the real session), `GDK_BACKEND=x11`, `GTK_USE_PORTAL=0`, `NO_AT_BRIDGE=1`, `GSETTINGS_BACKEND=memory`, a private runtime directory, and `REIO_STUDIO_AUDIO=null` so no real microphone or speaker is opened (opening the real microphone needs the owner's explicit yes). Wrap X commands in `timeout`. Screenshot only the app window (`import -window ID`). Stop only processes you started.

## Windows

The zip is cross-compiled on Linux against pinned MSYS2 UCRT64 packages (`tools/windows/gtk-packages.lock`, fetched by `fetch-gtk.py`, assembled by `package.py`; commands in `docs/build.md`). Facts learned the hard way:

- GTK's default Windows text backend never saw the private font. The program registers the font with fontconfig and switches Pango to its fontconfig backend through `_putenv_s` (the libraries read the C runtime's environment copy; `SetEnvironmentVariableW` does not reach it) and points `FONTCONFIG_PATH` at the shipped `etc\fonts`. See `registerBundledFont` in `src/ui/main.zig`.
- The GUI executable is a Windows-subsystem program (no console window); `--help` and `--version` attach to the parent console. Standard-error messages are invisible on Windows.
- GTK itself imports GStreamer DLLs, so they ship. Two GPL-only libraries ship too (jbigkit, lzo2); `NOTICE` records the licence consequences and the source offer.
- Verified once on a Windows 11 virtual machine (window, font, Characters tab, copy). A libvirt domain `win11` exists on the maintainer's machine (OpenSSH enabled; scheduled tasks with `/it` start a program in the console session; `virsh screenshot`, `send-key` and `qemu-monitor-command input-send-event` drive it). Credentials are not recorded here. The VM's libvirt `default` network needed a stale `virbr0` bridge (and its NetworkManager connection) removed first. Not verified on Windows: pasting into other programs, file dialogs and exports, audio, scaling, dark mode, double-click from Explorer, SmartScreen, the embedded icon.

## Release procedure

1. Bump the version in `build.zig.zon`, `src/ui/main.zig`, `src/cli/cli.zig` (and its test) and the docs that name it; keep the three equal.
2. Update docs in the same change; add a verification-log entry; run both test suites; commit.
3. Build and package: `tools/linux/package.sh OUT`; the Windows commands from `docs/build.md`; `sha256sum` both into `SHA256SUMS`. Unpack the Windows zip on the VM and run it.
4. `git tag -a vX.Y.Z`, push `main` and the tag, `gh release create vX.Y.Z --prerelease` with both files, `SHA256SUMS` and honest notes (what was and was not tested).
5. **Message the `dkbuild` session** with repo, tag, asset names and sums, build requirements and what is missing, so it can package the release for FenrirOS (owner's standing instruction; the 0.0.2 message is the template). A FenrirOS package builds with `-Dman-markdown=true`. Windows: the zip is assembled by `package.py` (it now also copies `data/locale` as `locale\`).

## Not done (in rough priority)

1. **Translations: the machinery is done, the translations are not.** All window text goes through `tr()`; `python3 tools/i18n.py extract|compile|check|update`, `po/README.md`, `docs/translating.md`. No language exists; find a speaker and settle terminology with the designer first (write none yourself). Open points: command-line text is English; very short messages ("place", "yes", "Any") have no translator context; there is no in-window or `config.toml` language setting (the language comes from the environment, on Windows from the display language, untested there); long translations were not checked for layout; `trn()` plurals are unused so far.
2. Audio: the level meter on a real microphone is unconfirmed (it did not move once on real hardware; the computation was changed to use the samples actually read and a text readout added, but never retested); recording has Stop and save but no Cancel (SPECS 7.5 asks for it); no device chooser; audio on Windows untested.
3. Transcription: alignment by token and split/merge/reorder; keyboard shortcuts (Ctrl+Z and the clipboard keys are not wired).
4. A dataset chooser in the window (datasets are chosen by argument or configuration).
5. Quality gates in SPECS section 9: Wayland, scaling and live theme changes, keyboard-only use of every tab, offline run with the network disabled, startup/RSS/latency measurements on a documented low-resource machine, package smoke test.
6. Packaging beyond tarball and zip: installer, signing, deb/rpm/Flatpak.
7. Windows: everything in the "Not verified" list above.

## Waiting on the owner or on data

- Reviewed data from the script's designer: voicing labels (upstream's are unconfirmed), which sounds are attested, articulation text, diagrams, examples, reference recordings, and any IPA mapping. Until then those parts stay visibly "missing"; never fill them in.
- The final icon glyph; whether the copyright line "Dakota James Owen Keeler" is right; whether `ai/SPECS.md` sections 2 and 3 (still say Windows is unsupported and bundled data is forbidden) should be edited; the audio backend (miniaudio, reused from util-terminal), CLI syntax, final storage schemas and performance budgets (SPECS section 11).
- The `gobject` package's own licence is unverified (`NOTICE`).
- No reference audio is bundled: no suitable public-domain set exists (`docs/data/asset-permissions.md`).

## Working rules that matter

Ask before adding dependencies, changing persistent formats or other consequential choices (already approved: toml-zig, gobject, pdf-zig, miniaudio from util-terminal, bundling the MIT script data). Check the owner's GitHub organisation (`BearzRobotics`) before any other dependency. Do not fabricate linguistic data, glyph meanings, IPA, audio or measurements. Report test results honestly, including what was not checked. Pushing, releasing and messaging other sessions are outward-facing: do them when asked or under a standing instruction (the `dkbuild` notice above), not otherwise.
