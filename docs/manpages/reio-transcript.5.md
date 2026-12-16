# NAME

reio-transcript - RE_iO Studio transcription project format, version 1

# DESCRIPTION

A transcription project is one UTF-8 JSON document (no BOM) holding aligned tracks. It is what **Save** writes and **Open** reads in the Transcription tab of `reio-studio(1)`. Text is stored exactly as typed: no Unicode normalization is applied, combining marks are kept, and RE_iO glyphs are stored as their private-use characters (for example `U+E000`), which display only with the RE_iO Script font.

# FORMAT

    {
      "format": "reio-studio-transcript",
      "version": 1,
      "title": "",
      "dataset": { "source": "...", "sha256": "..." },
      "segments": [
        { "text": "", "ipa": "", "reio": "", "note": "" }
      ]
    }

| Key | Type | Meaning |
|---|---|---|
| `format` | string | Must be `reio-studio-transcript`. Anything else is rejected. |
| `version` | integer | Must be `1`. Other versions are rejected, not guessed at. |
| `title` | string | Free text, at most 65,536 bytes. Optional. |
| `dataset.source` | string | Label or path of the glyph table in use when saved. Informational. |
| `dataset.sha256` | string | Lowercase hex SHA-256 of that table's exact bytes. Used to warn when a project is opened with a different dataset. Empty means unknown. |
| `segments` | array | One object per aligned unit, in order. At most 100,000. |
| segment `text`, `ipa`, `reio`, `note` | string | The four tracks. Each at most 65,536 bytes. Missing keys mean empty. |

Unknown keys are ignored. Key order on output is fixed as shown, indented two spaces. Objects of the wrong type, duplicate keys, invalid UTF-8, a file over 8 MiB, or invalid JSON cause the whole file to be rejected; the open document is not changed.

The tracks are the user's own input. Nothing converts ordinary text to IPA or RE_iO automatically, and a project makes no claim that the IPA and RE_iO tracks correspond. Typing codes are expanded to glyphs only through the loaded dataset, and codes that are not in it are kept as typed.

# DATASET MISMATCH

If `dataset.sha256` is empty or differs from the dataset in use, the program opens the project and shows a warning; glyph meanings could differ between dataset revisions. Nothing is rewritten or migrated. There is no version 0, so no migration exists yet.

# EXPORTS

Plain text: per segment, the non-empty tracks as lines `Text: `, `IPA: `, `RE_iO: `, `Note: `; segments are separated by a blank line.

CSV: header `text,ipa,reio,note`, every field quoted, quotes doubled, LF line ends, UTF-8.

PDF: A4 portrait, written with pdf-zig. Per segment, a block with the non-empty tracks labelled Text, IPA, RE_iO and Note (title in bold at the top if set), wrapped at spaces (an over-long word breaks by character), 11 pt body and 15 pt RE_iO, pages added as needed. The RE_iO Script font is embedded as a subset. Text, IPA and Note use built-in Helvetica when every character is WinAnsi, otherwise the TrueType font named by `pdf.font` in the configuration file (also embedded as a subset). A character no font can draw makes the export fail before anything is written (`UncoveredText`: segment, track and codepoint are reported). Tabs are printed as spaces; nothing else is changed. PDF metadata: title only.

# ENCODING AND TYPES

UTF-8 without BOM, LF line ends. Keys are lower case. Missing optional keys mean empty strings; `null` is not accepted for string fields. `version` is an integer. Key order on output is fixed as shown; readers must not depend on it.

# EXAMPLE

This file is `test/fixtures/synthetic/transcript-example.json` and is parsed by the test suite (synthetic text, not real data):

    {
      "format": "reio-studio-transcript",
      "version": 1,
      "title": "Example (synthetic)",
      "dataset": { "source": "synthetic fixture", "sha256": "" },
      "segments": [
        { "text": "sample line", "ipa": "sampəl", "reio": "", "note": "made up for documentation" }
      ]
    }

Open it with **Open…** in the Transcription tab; the status line warns that the dataset checksum is unknown.

# DIAGNOSTICS

`PATH is not a usable transcript project (ERROR). Nothing was changed.` with ERROR one of `TooLarge`, `InvalidJson`, `WrongFormat`, `UnsupportedVersion`, `InvalidUtf8`, `TooManySegments`, `CellTooLong`. Remedy: open a backup or correct the file; retry is safe. `Not saved: ERROR (PATH). Your work is still open and any existing file is unchanged.` Remedy: save elsewhere. `Opened. Warning: … different dataset revision` is not an error.

# SAVING

Files are written to a temporary file in the destination directory, flushed, then renamed over the destination. If any step fails the old file is untouched and the error is shown.

# COMPATIBILITY

Stability: pre-alpha. `version` is checked on every read; an unknown version is rejected, never guessed at, so a future version 2 cannot be misread as version 1. Unknown keys are ignored, so extra keys added by other tools are dropped when the program next saves. Platform independent (UTF-8 JSON, LF line ends written, either accepted).

# SECURITY CONSIDERATIONS

Files are untrusted input: size and field limits are enforced before use, JSON is parsed with the Zig standard library, nothing in a file is executed, and a rejected file never changes the open document. Strings may contain any Unicode text (including private-use characters and right-to-left text); the program displays them as text only.

# PRIVACY

The file contains only what you entered. It is not transmitted anywhere. It may contain personal text you typed; share it deliberately.

# CONCURRENCY AND ATOMICITY

Writes are atomic (temporary file in the same directory, flush, rename). Concurrent writers are not coordinated; the last rename wins.

# LIMITATIONS

No schema file is provided; the tables above are the specification. Comments are not allowed (JSON). Numbers other than `version` are not used.

# SEE ALSO

`reio-studio(1)`, `reio-dictionary(5)`, `docs/user/transcription.md`

# COPYRIGHT

Copyright (c) 2026 Dakota James Owen Keeler (owner to confirm). SPDX-License-Identifier: GPL-2.0-or-later for this documentation's program.

# LICENSE

See `reio-studio(1)`.

# VERSION

Describes format version 1 as written and read by reio-studio 0.0.3, 2026-12-15.
