# Asset permissions and using your own copies

| Asset | Where | Licence | Basis |
|---|---|---|---|
| Glyph table CSV | `data/reio-script/REiO-Script-glyphs.csv` | MIT | The script's designer permitted publication as open source under MIT (owner's statement; upstream `LICENSE` changed to MIT). Not a signed grant |
| Fonts | `data/reio-script/REiO-Script.ttf`, `REiO-Script-Attested.ttf` | MIT | Same. Embedded copyright field says MIT since upstream 0.0.4 |
| Program | `src/` | GPL-2.0-or-later; `src/core/` LGPL-2.1-or-later with the Simple-Library-Usage exception | `LICENSE`, `LICENSE.LGPL` |
| Dependencies | toml-zig, pdf-zig, gobject | see `NOTICE` | The gobject package's own licence file was not found; unverified |

## What the program installs

Nothing system-wide. At each start it writes its bundled font to `~/.cache/reio-studio/` and registers it for its own process. It never touches system fonts or desktop settings.

## Using your own data or fonts

- **Glyph table:** `reio-studio /path/to/table.csv`, or `dataset.path` in the config file. See `schema.md`. You are responsible for having the right to use the file.
- **Font for PDF export:** `pdf.font` names a TrueType file used for characters outside the built-in set. Pick a font whose licence allows embedding; the program embeds a subset, so a font that forbids embedding must not be used. Whether the program detects an embedding restriction was not tested.
- **Other assets:** reference recordings, diagrams and examples are not bundled; none may be added without a licence that permits it. Nothing is downloaded.

Do not assume redistribution rights for files you did not create.

## Audio clips (researched 2026-12-15)

Nothing in `data/` is audio, and no audio is bundled. What was found when looking for freely usable reference recordings of speech sounds, from web searches (not a legal opinion; check each file yourself):

| Source | What | Licence found | Usable here? |
|---|---|---|---|
| Wikimedia Commons, IPA sound recordings (many by one contributor) | One short Ogg Vorbis clip per IPA sound | Per file: CC BY-SA 3.0 or 4.0 on some, GFDL only on older ones | Only per file, with attribution and share-alike obligations to read; Ogg must be converted to WAV; clips are named by IPA description, so a link to an RE_iO sound needs a reviewed mapping that does not exist |
| IPA Handbook audio (University of Victoria mirror) | Recordings accompanying the IPA Handbook | Personal use; "may not be incorporated in another product without permission" | No |
| Other IPA chart sites | Sound charts | Not stated in the results | Unknown: do not use without a stated licence |

No source found was CC0 or public domain as a set. The program therefore accepts a clip only when its author, source address and licence are recorded (`docs/manpages/reio-clips.5.md`), and stores each clip's SHA-256.

When adding clips to the project (not just locally): record the exact file page, author, date retrieved and licence text in a provenance file next to the clips, keep share-alike material clearly separate from the MIT data, and ask a person with legal knowledge if unsure. The designer's own permission (MIT for the script) does not cover other people's recordings.
