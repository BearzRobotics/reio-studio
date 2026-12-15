# Data and file versions, and migration

| Thing | Version | Where defined | Migration |
|---|---|---|---|
| Glyph table CSV | upstream header of commit 280cdc2 (17 columns); no version field | `schema.md` | None. A different header is rejected. A future upstream layout needs a new importer, added deliberately |
| Transcript project | `format: reio-studio-transcript`, `version: 1` | `reio-transcript(5)` | None needed yet. Other versions are rejected, never guessed at |
| Dictionary | `format: reio-studio-dictionary`, `version: 1` | `reio-dictionary(5)` | None needed yet; same rule |
| Config | no version field | `reio-studio-config(5)` | None; unknown keys are ignored |

## Rules the program follows

1. A file with an unknown `format` or `version` is refused with a message; it is never partly read or rewritten.
2. When a new version is introduced, the program will read older versions and write only the new one on an explicit save. Until a version 2 exists there is nothing to migrate and no migration code has been tested.
3. Before upgrading, back up your files (copy them, or use the dictionary's Export). See `docs/user/troubleshooting.md`.

## Dataset revisions and projects

A transcript project records the SHA-256 of the dataset it was made with. Opening it with a different dataset shows a warning because glyph meanings could differ. Nothing is changed. The checksum is of the exact bytes, so a re-saved but equivalent CSV also triggers the warning.
