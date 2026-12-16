# RE_iO Studio

A desktop program (Zig, GTK 4) to explore, compare and transcribe the sounds of the RE_iO script, and a **character map** for the RE_iO Script font: look up a glyph, copy it, paste it anywhere. It works offline and never uses the network.

Status: **pre-release 0.0.3**. Most of the specification works (see below), but it has had little testing outside the developer's Linux machine, and the Windows download has only been run under Wine. No data in the program has been reviewed by the script's designer; the program says so wherever it matters.

## What it does

| Tab | What you can do |
|---|---|
| Explorer | Search and filter 2268 sounds by place, manner, voicing, typing code or code point; compare two sounds; copy a glyph or description |
| Transcription | Write four-track transcripts (text, IPA, RE_iO, notes); insert glyphs by typing code; undo/redo; export text, CSV, PDF |
| Atlas | Grid of sounds by manner and place family, with a plain list alongside |
| Characters | Character map: every glyph of the font in a searchable grid; copy a glyph, its code point or its typing code; gather several in a Copy box |
| Practice | Text exercises built from the table: identify the glyph, compare two sounds, type the code |
| Audio | Play clips and record your own voice on an explicit press (recordings stay on your computer) |
| Dictionary | Your own word list with several pronunciations; import and export with preview |

There is also a command-line tool, `reio-cli`, to validate the table, list and show sounds, and convert typing codes (`docs/user/command-line.md`).

## Download and run

Downloads are on the [releases page](https://github.com/BearzRobotics/reio-studio/releases).

- **Windows (64-bit):** unzip `reio-studio-0.0.3-windows-x86_64.zip` completely, then double-click `reio-studio.exe`. No installer or administrator rights are needed. See `docs/windows.md`.
- **Linux (x86-64):** unpack `reio-studio-0.0.3-linux-x86_64.tar.gz` and run `bin/reio-studio`. It needs GTK 4 (4.10 or newer) installed.

Both contain the documentation (`docs/`), the font (`fonts/`) and the licences. To start with your own table: `reio-studio TABLE.csv`.

## Build from source

Needs Zig 0.17.1 and, for the GUI, the GTK 4 development files. Zig fetches the other dependencies by hash.

    zig build            # reio-studio and reio-cli into zig-out/bin/
    zig build test       # headless tests

To install (menu entry, icon, documentation and manuals; no root needed for your home directory):

    zig build -Doptimize=ReleaseSafe --prefix ~/.local

Manual pages are installed as Markdown by default; real roff man pages (`-Dman-roff=true`) and `dkman` placement (`-Dman-markdown=true`) are options. Exact toolchain, offline builds, installation layout, the Windows cross-build and releases: `docs/build.md`.

## Documentation

Everything is plain text under `docs/` and readable offline: `docs/user/` (start with `getting-started.md`), `docs/manpages/` (command, configuration and file-format references), `docs/data/` (dataset schema, provenance, limits), `docs/architecture.md`, `docs/decisions/`, `docs/build.md`, `docs/windows.md`, `docs/translating.md`, `docs/handoff.md`. The project rules are in `ai/` (`SPECS.md`, `DOCUMENTATION.md`).

## License

Copyright (c) 2026 Dakota James Owen Keeler.

- **The programs** (GUI, CLI, everything outside `src/core/`) are free software under the GNU General Public License, version 2 or (at your option) any later version (`GPL-2.0-or-later`, text in `LICENSE`), the same as DKDE.
- **The core library** (the `reio_core` module, `src/core/`) is under `LGPL-2.1-or-later WITH Simple-Library-Usage-exception` (`LICENSE.LGPL`), following util-core, so a program built with it need not be under the GPL. It must stay free of GTK.
- Each source file names its license in its first line.
- The bundled RE_iO Script data and fonts (`data/reio-script/`) are the designer's work, under the MIT License (`data/reio-script/LICENSE`); the phonetic classification they are based on is Luciano Canepari's. See `data/reio-script/PROVENANCE.md`.
- Dependencies keep their own licenses (toml-zig: LGPL-2.1-or-later with the Simple Library Usage exception; its notice must be shown by programs that use it).

The program copyright line follows the owner's other projects and is not yet confirmed.
