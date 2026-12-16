# Architecture

This page describes what is implemented (checked against `src/` on 2026-12-15). Planned work is in the last section and in `ai/SPECS.md`; it is kept apart from actual behaviour.

## Layers and licences

```text
  src/ui/*        GTK4 views and entry point            GPL-2.0-or-later
     |  borrows datasets, owns view state
     v
  src/app/*       config, files, PDF export             GPL-2.0-or-later
     |  GUI-free, tested headless
     v
  src/core/*      importer, query, atlas, transcript,   LGPL-2.1-or-later WITH
                  dictionary (no GTK, no I/O)           Simple-Library-Usage-exception
```

Arrows point from user to dependency: `ui` may import `app` and `core`; `app` may import `core`; `core` imports nothing but the Zig standard library and must never import GPL code or GTK. Licensing consequence: `docs/decisions/2026-12-14-licence.md`. Bundled script data and fonts are MIT (`data/reio-script/`).

## Modules

| Module | File | Responsibility |
|---|---|---|
| csv | `src/core/csv.zig` | RFC 4180 reader over an in-memory buffer; validates UTF-8, strips a BOM, rejects unterminated or stray quotes |
| dataset | `src/core/dataset.zig` | Validates the exact 17-column upstream header and every field; duplicate codepoints and typing codes; limits 16 MiB / 100,000 rows; all-or-nothing with a `Diagnostic` (record, field, message); carries the SHA-256 of its input |
| query | `src/core/query.zig` | `Filter`, `search`, `distinct`, `compare`, `related`, `withDimension`; exact label comparison, no phonetic inference |
| atlas | `src/core/atlas.zig` | Property grid (manner by place family) counted from dataset fields only; per-cell sound lists; never uses chart geometry |
| transcript | `src/core/transcript.zig` | Segments with four tracks, snapshot undo/redo (200 steps), find, typing-code conversion through the dataset, project JSON v1, text and CSV export |
| dictionary | `src/core/dictionary.zig` | Entries (several pronunciations, origin `user`/`imported`), search, JSON v1, import preview and explicit policies |
| practice | `src/core/practice.zig` | Seeded generator for identify, compare and construct questions from dataset fields; answer checking; no I/O, no state saved |
| wav | `src/core/wav.zig` | Bounds-checked 16-bit PCM WAV reader and writer; no I/O |
| clips | `src/core/clips.zig` | Clip manifest (`reio-clips` v1): provenance validation, library, JSON; no I/O |
| audio | `src/app/audio.zig` + `third_party/audio/ra.c`, `third_party/miniaudio/` | Non-blocking playback and capture over miniaudio (C); polled, never calls back into Zig |
| recordings | `src/app/recordings.zig` | On-disk clip store: atomic writes, manifest, checksum-checked loading |
| practice_view | `src/ui/practice_view.zig` | Practice tab: question display, retry, reveal, session counts |
| audio_view | `src/ui/audio_view.zig` | Audio tab: record, play, delete, add a clip with provenance; a 50 ms timer polls the devices |
| config | `src/app/config.zig` | `config.toml` via toml-zig with tight limits |
| paths | `src/app/paths.zig` | Per-OS file locations (XDG on Linux, `%APPDATA%`/`%LOCALAPPDATA%` on Windows); the only place that knows them |
| files | `src/app/files.zig` | Atomic write (temp file, flush, rename) and bounded read (8 MiB) |
| pdf_export | `src/app/pdf_export.zig` | A4 transcript PDF through pdf-zig; checks every character is drawable before writing |
| cli | `src/cli/cli.zig`, `src/cli/main.zig` | `reio-cli`: validate, list, show, convert; text and JSON output; headless |
| main | `src/ui/main.zig` | Arguments, config, dataset and font registration, tab notebook |
| browser | `src/ui/browser.zig` | Explorer tab |
| atlas_view | `src/ui/atlas_view.zig` | Atlas tab |
| charmap_view | `src/ui/charmap_view.zig` | Characters tab: virtualized grid of every dataset glyph (`GtkGridView` over a string model), search through `query.search`, copy buttons and the Copy box |
| transcript_view | `src/ui/transcript_view.zig` | Transcription tab, file dialogs, discard prompt |
| dictionary_view | `src/ui/dictionary_view.zig` | Dictionary tab, import preview dialog |

## Command-line tool

`src/cli/cli.zig` (GPL) implements `reio-cli`: `run(gpa, io, env, args, out, err)` parses arguments, loads the table (`-d`, else config `dataset.path`, else the embedded copy), and calls `core.dataset`, `core.query` and `core.transcript.convertTypingCodes`. It takes its streams as parameters so tests run it headless; `src/cli/main.zig` collects arguments, runs it, then writes the buffered output, so a failed run leaves standard output empty. It links no GTK. See `reio-cli(1)`.

```text
  argv --> cli.run --> parse options --> load table --> command --> out / err buffers
                                                  |                       |
                                          core (parse, query,       main.zig writes
                                          convert)                  fd 1, then fd 2
```

## Data flow

```text
  bundled CSV (embedded) --.
  operand FILE.csv ---------+--> dataset.parse --> Dataset (immutable, arena-owned)
  config dataset.path ------'         |  all-or-nothing; error -> window message
                                      |
          .-------------------------- +-------------------------.
          |                           |                         |
     query.search               atlas.build               transcript.convert
     (Explorer)                 (Atlas)                   TypingCodes (Transcription)
          |                           |                         |
          '--- selected sound index --+--> "Insert selected" ---'
```

Prose: one `Dataset` is parsed once at start-up and borrowed read-only by every view. The Explorer, Atlas and Characters tabs all write the same `selected` sound index, which the Transcription tab reads. Typing codes are resolved only through the loaded dataset; unknown tokens are kept as typed and reported.

```text
  Transcript (in memory) --toJson--> files.writeAtomic --> project.json
        ^                                                       |
        '------------------ fromJson <-- files.readAll <--------'
        |
        +--> toPlainText / toCsv ---------------------------> export files
        '--> pdf_export.render (fonts embedded as subsets) --> export.pdf

  Dictionary (in memory) --toJson--> writeAtomic after EVERY change
        ^                            $XDG_DATA_HOME/reio-studio/dictionary.json
        '--- fromJson at start-up; an unreadable store is never overwritten
```

## Ownership and lifetime

- A `Dataset` owns its strings in an arena; views hold a pointer and must not outlive it. `main` frees it on exit.
- A `Transcript` and a `Dictionary` own all their strings with the allocator given to `init`; views own the model.
- File parsing is all-or-nothing: on any error the existing document is unchanged.
- Dictionary import copies entries; the incoming file's dictionary is freed after the choice is made.

## Threading

Everything, including file I/O, runs on the GTK main thread. File sizes are bounded (8 to 16 MiB), so I/O is short, but a slow disk or network filesystem would block the window. No worker threads exist; GTK widgets are never touched from another thread.

## Persistence and failure behaviour

| Data | Location | Written | On failure |
|---|---|---|---|
| Transcript project | user-chosen file | Save / Save As (atomic) | message in window; old file untouched; work stays open |
| Text / CSV / PDF export | user-chosen file | Export (atomic) | message names the reason; PDF fails before writing if a character cannot be drawn |
| Dictionary store | `$XDG_DATA_HOME/reio-studio/dictionary.json` | after every change (atomic) | message; entry stays in window; use Export |
| Recordings | `$XDG_DATA_HOME/reio-studio/recordings/` (`library.json` + WAV) | when a recording stops (WAV first, then manifest, both atomic) | message; recording lost; manifest never overwritten if unreadable |
| Clip library | `$XDG_DATA_HOME/reio-studio/clips/` | when a clip is added or deleted | message; nothing half-written |
| Font cache copy | `$XDG_CACHE_HOME/reio-studio/REiO-Script.ttf` | every start | stderr message; font notice in window |
| Config | `$XDG_CONFIG_HOME/reio-studio/config.toml` | never written by the program | n/a |

## Platforms

Linux is the tested platform. The headless code avoids POSIX-only calls (no `std.c`; arguments via `std.process.Args.toSlice`; paths via `paths.zig`) and is built and tested for Windows under Wine. Platform-specific code is isolated: font registration in `src/ui/main.zig` (fontconfig or GDI), the fontconfig link in `build.zig`. See `docs/windows.md`.

## Theme

The program uses GTK's system theme and nothing else; it ships one small application CSS rule set (font family for RE_iO text areas). See `docs/user/theming.md` and `docs/decisions/2026-12-14-dkde-theme-interface.md`.

## Not implemented (planned in `ai/SPECS.md`)

Audio-based exercises, a device chooser, bundled reference clips and a reviewed sound-to-clip mapping (7.5), later research tools (7.6), the remaining parts of section 8 (stable syntax review, desktop entry, icon, installed manual pages, completions), a dataset chooser in the GUI, token-level transcript alignment, installation files (desktop entry, icon, packaging), DKDE-specific theme adapter.
