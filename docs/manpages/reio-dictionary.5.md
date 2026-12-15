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

A file over 16 MiB, invalid UTF-8 or JSON, a NUL character in any string, or any invalid entry rejects the whole file; the message names the entry number. Unknown keys are ignored. Output has a fixed key order, two-space indent, and keeps entry order.

# KEYS AND DUPLICATES

An entry is identified by its headword and language, compared byte for byte. The program refuses to add or edit an entry onto a key that already exists. The same headword in another language is a different entry.

# IMPORT

Import first shows a preview: how many entries are new, identical to an existing entry, in conflict (same key, different content) or repeated earlier in the same file. Then you choose one of:

- **Add new only** (default): existing entries are never touched; conflicts are skipped.
- **Keep both on conflict**: a conflicting entry is added with ` (imported)` appended to its language so keys stay unique.
- **Replace conflicting**: the existing entry is replaced by the imported one. This is the only way an import changes an existing entry.
- **Cancel**: nothing changes.

Imported entries get origin `imported` whatever the file says. They are read-only in the program; **Copy to new** makes an editable copy.

# STORAGE AND BACKUPS

The store is `$XDG_DATA_HOME/reio-studio/dictionary.json` (default `~/.local/share/reio-studio/dictionary.json`). It is rewritten atomically (temporary file, flush, rename) after every change, so there is nothing to save. If the file exists but cannot be read or is invalid, the program shows why, does **not** overwrite it, and changes stay in the window only; use **Export…** to keep them. To back up, copy the file or use **Export…**; to restore, copy it back or use **Import…**. Nothing is sent anywhere.

# SEE ALSO

`reio-studio(1)`, `reio-transcript(5)`, `docs/user/dictionary.md`
