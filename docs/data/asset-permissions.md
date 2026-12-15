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
