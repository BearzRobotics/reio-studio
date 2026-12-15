# Architecture (planned; no code exists yet)

Everything below is the SPECS section 4 design plus milestone 0 findings, not implemented behaviour.

```text
 local CSV + fonts (user-supplied)     reviewed supplemental data
            |                                   |
            +------- import / validate ---------+
                            |
                      core (no GTK)
                    /       |       \
                  cli    project    ui (GTK4)
                                      |
                              system GTK theme
```

Arrows are data flow. `core` owns immutable, indexed datasets; `ui` borrows read-only views.
Modules: core, import, project, ui, theme, audio, cli, in one repository.

Milestone 0 constraints: core and import are testable headless against `test/fixtures/synthetic/`.
Import is transactional: any row error rejects the whole file with row/field diagnostics.

## Implemented so far

- `src/core/csv.zig`: RFC 4180 reader over an in-memory buffer; validates UTF-8, strips a BOM, rejects unterminated or stray quotes. Fields are copied into the caller's arena.
- `src/core/dataset.zig`: validates the exact 17-column upstream header, field types, codepoint scalar range, duplicate codepoints and typing codes; limits 16 MiB / 100,000 rows. Returns an arena-owned `Dataset` or a `Diagnostic` (record, field, message). Any error rejects the whole input. Labels are verbatim; `voicing` is an unconfirmed upstream label.
- `src/ui/main.zig`: GUI entry point (GPL). `--help`/`--version` before GTK starts; loads the dataset (operand, else config), lists sounds in a `GtkListBox`, and shows load errors in the window. The dataset lives for the whole run.
- `src/core/query.zig`: `Filter`/`matches`/`search`, `distinct` values per dimension, `compare`, `related` and `withDimension` (change one dimension, keep the others; may return none or several, which callers must show). Exact-string comparison of labels; no phonetic inference.
- `src/ui/browser.zig`: the explorer view (search, filters, list, detail, pin, copy) over a borrowed dataset; the detail pane lists `related` sounds per dimension (checked in a screenshot with the real CSV).
- `src/app/config.zig`: `config.toml` parser (toml-zig, tight limits); GUI-free, so it can be tested headless.
- Not yet: file I/O, provenance record, indexes, CLI, GUI, config .

- Bundled data (`data/reio-script/`, MIT): the CSV is embedded in the executable and the core test build; the font is embedded, written to the user cache at start-up and registered with fontconfig for the process.
- `src/core/transcript.zig`: transcription model (segments with four tracks), snapshot undo/redo (bounded, same-cell typing merged), find, typing-code conversion through the dataset, project JSON v1 (`toJson`/`fromJson`, bounded sizes, dataset SHA-256), plain-text and CSV export. `Dataset` now carries the SHA-256 of its input bytes.
- `src/app/files.zig`: atomic write (temp file in the same directory, flush, rename) and bounded read.
- `src/core/atlas.zig`: property grid (manner by place family) counted from dataset fields only, plus per-cell sound lists; never uses chart geometry.
- `src/ui/atlas_view.zig`: the Atlas tab (grid, text list as the accessible alternative, detail panel listing missing material explicitly).
- `src/core/dictionary.zig`: dictionary model (entries with several pronunciations, origin `user`/`imported`), search, JSON v1 (`toJson`/`fromJson`, bounded, names the bad entry), import preview (`planImport`) and `applyImport` with explicit policies; duplicates (same headword and language) are never merged or overwritten except by an explicit `replace`.
- `src/ui/dictionary_view.zig`: the Dictionary tab; atomic store under the XDG data dir written after every change (never overwrites an unreadable store); import preview dialog.
- `src/ui/transcript_view.zig`: the Transcription tab; rows rebuilt from the model on structural changes, in-place model updates while typing; file dialogs, discard prompt.
- `src/app/pdf_export.zig`: PDF export with pdf-zig (v0.14.0, pinned by hash): checks every cell is drawable first, lays out A4 pages, embeds the RE_iO font (and the optional `pdf.font`) as subsets. GPL app layer over the LGPL pdf-zig; see `NOTICE`.
