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

# SAVING

Files are written to a temporary file in the destination directory, flushed, then renamed over the destination. If any step fails the old file is untouched and the error is shown.

# SEE ALSO

`reio-studio(1)`, `docs/user/transcription.md`
