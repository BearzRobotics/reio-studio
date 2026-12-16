# NAME

reio-dictionary - RE_iO Studio dictionary file format, version 1

# DESCRIPTION

The dictionary is one UTF-8 JSON document (no BOM). It is the file the Dictionary tab of `reio-studio(1)` keeps as its store, and what **Export…** writes and **Import…** reads. Text is stored exactly as typed: no Unicode normalization, no case folding. RE_iO glyphs are stored as their private-use characters. The program supplies no entries and checks nothing against any language: every entry is user data or came from a file the user chose.

# FORMAT

    {
      "format": "reio-studio-dictionary",
      "version": 1,
      "entries": [
        {
          "origin": "user",
          "headword": "",
          "language": "",
          "pronunciations": [ { "system": "ipa", "text": "" } ],
          "gloss": "",
          "notes": "",
          "source": ""
        }
      ]
    }

| Key | Type | Meaning |
|---|---|---|
| `format` | string | Must be `reio-studio-dictionary`. |
| `version` | integer | Must be `1`. Other versions are rejected. |
| `entries` | array | At most 100,000. |
| `origin` | string | `user` (written in this program) or `imported` (read from a file). Anything else is rejected. There is no "reviewed" origin: the program cannot tell reviewed material from any other. |
| `headword`, `language` | string | Required, non-empty, at most 1,024 bytes each. `language` is the user's own tag. |
| `pronunciations` | array | At most 32 objects with `system` (`ipa`, `reio` or `other`) and non-empty `text` (at most 1,024 bytes). Order is kept. |
| `gloss`, `notes`, `source` | string | Optional, at most 65,536 bytes each. |

The core accepts up to 16 MiB, but the application reads files with an 8 MiB limit, so a file between 8 and 16 MiB is refused when the store is loaded or a file is imported (shown as a "Cannot read PATH: …" message; the exact error name was not tested). A file over the limit, invalid UTF-8 or JSON, a NUL character in any string, or any invalid entry rejects the whole file; the message names the entry number. Unknown keys are ignored. Output has a fixed key order, two-space indent, and keeps entry order.

# KEYS AND DUPLICATES

An entry is identified by its headword and language, compared byte for byte. The program refuses to add or edit an entry onto a key that already exists. The same headword in another language is a different entry.

# IMPORT

Import first shows a preview: how many entries are new, identical to an existing entry, in conflict (same key, different content) or repeated earlier in the same file. Then you choose one of:

- **Add new only** (default): existing entries are never touched; conflicts are skipped.
- **Keep both on conflict**: a conflicting entry is added with ` (imported)` appended to its language so keys stay unique.
- **Replace conflicting**: the existing entry is replaced by the imported one. This is the only way an import changes an existing entry.
- **Cancel**: nothing changes.

Imported entries get origin `imported` whatever the file says. They are read-only in the program; **Copy to new** makes an editable copy.

# ENCODING AND TYPES

UTF-8 without BOM. All keys listed are strings except `version` (integer), `pronunciations` and `entries` (arrays). Missing optional keys mean empty; `null` is not accepted for strings. Ordering: entries are kept in the order added or imported; there is no sort key.

# EXAMPLE

This file is `test/fixtures/synthetic/dictionary-example.json` and is parsed by the test suite (made-up entry, not real linguistic data):

    {
      "format": "reio-studio-dictionary",
      "version": 1,
      "entries": [
        {
          "origin": "user",
          "headword": "sample-word",
          "language": "Example language (synthetic)",
          "pronunciations": [
            { "system": "ipa", "text": "sampəl" },
            { "system": "other", "text": "SAM-pul" }
          ],
          "gloss": "a made-up entry for documentation",
          "notes": "Not real linguistic data.",
          "source": "docs example"
        }
      ]
    }

Use **Import…** on it: the preview shows one new entry.

# DIAGNOSTICS

`Not saved: …` (empty headword, empty language, field too long, too many pronunciations, empty pronunciation, NUL character, invalid UTF-8, duplicate key, dictionary full). `PATH is not a usable dictionary (ERROR, entry N). Nothing was imported.` where ERROR is `TooLarge`, `InvalidJson`, `WrongFormat`, `UnsupportedVersion`, `InvalidUtf8`, `TooManyEntries`, `UnknownValue` (bad `origin` or `system`) or one of the field errors, and N is the 1-based entry. Retrying after correcting the file is safe.

# STORAGE AND BACKUPS

The store is `$XDG_DATA_HOME/reio-studio/dictionary.json` (default `~/.local/share/reio-studio/dictionary.json`); on Windows `%APPDATA%\reio-studio\dictionary.json`. It is rewritten atomically (temporary file, flush, rename) after every change, so there is nothing to save. If the file exists but cannot be read or is invalid, the program shows why, does **not** overwrite it, and changes stay in the window only; use **Export…** to keep them. To back up, copy the file or use **Export…**; to restore, copy it back or use **Import…**. Nothing is sent anywhere.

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

`reio-studio(1)`, `reio-transcript(5)`, `docs/user/dictionary.md`

# COPYRIGHT

Copyright (c) 2026 Dakota James Owen Keeler (owner to confirm). SPDX-License-Identifier: GPL-2.0-or-later for this documentation's program.

# LICENSE

See `reio-studio(1)`.

# VERSION

Describes format version 1 as written and read by reio-studio 0.0.2, 2026-12-15.
