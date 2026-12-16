# NAME

reio-clips - RE_iO Studio clip library manifest, version 1

# DESCRIPTION

A clip library is a folder holding WAV files and one UTF-8 JSON document (no BOM) named `library.json` that describes them. `reio-studio(1)` keeps two such folders: your own recordings and the clips you added from other people. The Audio tab reads and rewrites the manifest; you can also edit it by hand while the program is not running. The program supplies no clips. Every clip made by someone else must state who made it, where it came from and under what licence.

# FORMAT

The example below is `test/fixtures/synthetic/clips-example.json`, parsed by the test suite (made-up entries; no such audio files exist):

    {
      "format": "reio-clips",
      "version": 1,
      "clips": [
        {
          "id": "example-tone",
          "kind": "reference",
          "file": "clips/example-tone.wav",
          "title": "Example tone",
          "sound": "",
          "sound_review": "unreviewed",
          "source_label": "",
          "author": "Example Author",
          "source_url": "https://example.invalid/example-tone",
          "licence": "CC0-1.0",
          "licence_url": "https://creativecommons.org/publicdomain/zero/1.0/",
          "sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
          "created": "",
          "notes": "A made-up entry for the manual; no such file exists."
        },
        {
          "id": "rec-20261215-193000-1",
          "kind": "recording",
          "file": "rec-20261215-193000-1.wav",
          "title": "",
          "sound": "U+E000",
          "sound_review": "unreviewed",
          "source_label": "",
          "author": "",
          "source_url": "",
          "licence": "",
          "licence_url": "",
          "sha256": "",
          "created": "2026-12-15T19:30:00Z",
          "notes": ""
        }
      ]
    }

| Key | Type | Meaning |
|---|---|---|
| `format` | string | Must be `reio-clips`. |
| `version` | integer | Must be `1`. Other versions are rejected. |
| `clips[].id` | string | Unique; 1 to 64 characters of `a-z 0-9 . _ -`, not starting with `.`. Recordings are named `rec-YYYYMMDD-HHMMSS-N` (UTC). |
| `clips[].kind` | string | `reference` (made by someone else) or `recording` (made in this program). |
| `clips[].file` | string | Path inside the folder, `/` separators, ending `.wav`. No leading `/`, drive letter, backslash, empty or `.`/`..` part. |
| `clips[].title` | string | Optional label. |
| `clips[].sound` | string | Optional `U+XXXX` (upper-case hex) naming a sound of the loaded glyph table. The claim of whoever made the entry. |
| `clips[].sound_review` | string | `unreviewed` (default) or `reviewed`. The program never sets `reviewed` by itself and never infers a link. |
| `clips[].source_label` | string | The label the source gave the clip (for example an IPA name), shown as the source's words. |
| `clips[].author` | string | Required for `reference`. |
| `clips[].source_url` | string | Required for `reference`; must start `https://` or `http://`. |
| `clips[].licence` | string | Required for `reference`: an SPDX identifier where one exists, otherwise the licence's name. |
| `clips[].licence_url` | string | Optional. |
| `clips[].sha256` | string | Required for `reference`: 64 lower-case hex digits, the SHA-256 of the file. Written for recordings too. Playback is refused when the file no longer matches. |
| `clips[].created` | string | Required for `recording`: ISO 8601 UTC time. |
| `clips[].notes` | string | Optional free text. |

Fields are at most 512 bytes (`notes`: 16 KiB). Unknown keys are ignored when reading and not preserved when the program rewrites the file. At most 20 000 clips; the file is at most 8 MiB.

# ENCODING AND LIMITS

UTF-8, validated; text is stored exactly as typed. The audio files themselves must be uncompressed 16-bit PCM WAV, mono or stereo, 8000 to 96000 Hz, at most 64 MiB of sample data (the Audio tab reads at most 8 MiB per file when adding a clip). Other WAV encodings (float, 24-bit, compressed, WAVE_FORMAT_EXTENSIBLE) are refused by name.

# VALIDATION AND ERRORS

A manifest with any invalid clip is refused as a whole; the program then leaves the file untouched, turns the feature off for that folder and says so in the Audio tab. Reading reports the first bad clip's position internally. Errors by name: `InvalidJson`, `WrongFormat`, `UnsupportedVersion`, `UnknownValue` (an unknown `kind` or `sound_review`), `TooLarge`, `InvalidUtf8`, `EmptyId`, `BadId`, `DuplicateId`, `BadFile`, `BadSound`, `MissingAuthor`, `MissingSource`, `BadSourceUrl`, `MissingLicence`, `BadChecksum`, `MissingCreated`, `FieldTooLong`, `TooManyClips`.

# WRITING AND PARTIAL FAILURE

Every file, including the manifest, is written to a temporary file in the same folder and renamed into place. A new clip's WAV is written before the manifest names it; if the manifest cannot be written the WAV is removed again. Deleting removes the manifest entry first and the file second: if only the second step fails the entry is gone and the file stays behind (the program says so; delete it by hand).

# FILES

`library.json` and the WAV files named in it, in the folder given by `audio.recordings_dir` / `audio.clips_dir` (`reio-studio-config(5)`), by default `~/.local/share/reio-studio/recordings` and `.../clips` (Windows: `%LOCALAPPDATA%\reio-studio\recordings` and `\clips`).

# SECURITY

Files added by a user are untrusted input. The WAV reader checks every length against the bytes present and against fixed limits (tested with random bytes), and no third-party audio decoder runs in the process. A clip's checksum is verified at each playback, so a file swapped after it was added is not played. The licence and author fields are the adder's statements and are not verified.

# COMPATIBILITY

Version 1 only. A future version bumps `version`; older programs refuse it rather than guess.

# SEE ALSO

`reio-studio(1)`, `reio-studio-config(5)`, `docs/user/audio.md`, `docs/data/asset-permissions.md`

# VERSION

Describes format version 1 as implemented in `src/core/clips.zig` (pre-alpha).
