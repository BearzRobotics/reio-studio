# Dataset schema (glyph table CSV)

This is the format the program reads, as implemented in `src/core/dataset.zig`. It is the upstream `reio-script` table; this page describes what the importer enforces, not what upstream promises.

## File rules

- UTF-8, optionally with a byte-order mark (stripped). Invalid UTF-8 rejects the file.
- RFC 4180 style CSV: comma separated, fields may be quoted with `"` (doubled inside), records end in LF or CRLF. An unterminated quote, or a quote inside an unquoted field, rejects the file.
- At most 16 MiB and 100,000 data rows.
- The header line must match the 17 names below exactly, in this order. A different header is rejected, not guessed at; this protects against silently misreading a future upstream layout.
- Any invalid row rejects the **whole** file. Nothing is partly loaded. The window shows the record number, the field and the reason (for example `record 7, field 'codepoint': duplicate codepoint`).

## Columns

| # | Column | Type and rule | Meaning |
|---|---|---|---|
| 1 | `codepoint` | `U+` and 4 to 6 hex digits; a Unicode scalar (not a surrogate, at most `U+10FFFF`); unique in the file | Private Use Area character of the sound's glyph |
| 2 | `glyph` | non-empty text | Upstream glyph id |
| 3 | `row` | unsigned integer | Position in the upstream chart (kept; not used by the program for any claim) |
| 4 | `col` | unsigned integer | Position in the upstream chart (same) |
| 5 | `row_group` | unsigned integer | Chart grouping |
| 6 | `row_in_group` | unsigned integer | Chart grouping |
| 7 | `col_group` | unsigned integer | Chart grouping |
| 8 | `col_in_group` | unsigned integer | Chart grouping |
| 9 | `attested_in_speech` | `yes` or `no` | Upstream's flag that the sound is found in human speech. A source assertion; not verified here |
| 10 | `has_ink` | `yes` or `no` | Upstream: the glyph has drawn strokes |
| 11 | `typing_code` | non-empty; unique in the file | Code typed to enter the sound, for example `a111` |
| 12 | `place_code` | text, may be empty | Upstream place code |
| 13 | `place_name` | non-empty | Place label (upstream, Canepari's names assigned by counting) |
| 14 | `place_family` | text, may be empty | Broader place group; the Atlas columns |
| 15 | `manner` | non-empty | Manner label; the Atlas rows |
| 16 | `manner_code` | text, may be empty | Upstream manner code |
| 17 | `voicing` | non-empty | Upstream's **inferred** voiced/voiceless label; the designer has not confirmed it |

Labels are kept byte for byte. Comparison of labels (filters, grids) is exact, so `Alveolar` and `alveolar` are different values.

## What the program does not have

There is no IPA column and no articulation text. The program shows exactly these fields and nothing derived from them as fact. See `mapping-limitations.md`.

## Observed in the bundled copy

2,268 rows; codepoints `U+E000` to `U+E8DB`; 566 attested; 63 place names; 18 manners; 13 place families. Measurements are in `upstream-reio-script.md`.

## Errors

| Message (Diagnostic) | Cause | Remedy |
|---|---|---|
| `header column count differs…` / `header column name or order differs…` | File is not this layout | Use the upstream table, or fix the header |
| `wrong number of fields` | A record has a different number of fields | Check quoting and commas in that record |
| `duplicate codepoint` / `duplicate typing code` | Two rows share a key | Remove or correct one of them |
| `expected yes or no`, `expected a non-negative integer`, `must not be empty`, `not a Unicode scalar value`, … | The named field is invalid | Correct the field in that record |
| `input exceeds size limit`, `too many rows` | Over 16 MiB or 100,000 rows | Split or trim the file |

The file is only ever read; retrying is always safe and nothing needs cleaning up.
