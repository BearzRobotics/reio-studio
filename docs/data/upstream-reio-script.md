# Upstream dataset: reio-script

Provenance record (SPECS section 3). Inspected 2026-12-14 by reading from GitHub into a scratch directory; **nothing was copied into this repository.**

| Field | Value |
|---|---|
| Source | https://github.com/BearzRobotics/reio-script |
| Commit inspected | `280cdc28365512a611ba438993318b6674517efd` (main, 2026-11-20) |
| Version | At the commit inspected, README and CHANGELOG said 0.0.3 and `VERSION` said `0.0.1`. Fixed upstream in `eee03f6` (0.0.4); all now agree. |
| Permissions | `LICENSE`: "All Rights Reserved... No licence is granted." Do not bundle or redistribute. Request permission from the designer. |
| Review status | Unreviewed draft per upstream README |
| CSV | `data/REiO-Script-glyphs.csv`, sha256 `65abadabf719e237446d7f86965fef0036fc129e26b4326a60fbe60b42c3fe99` |
| Fonts | `font/REiO-Script.ttf` sha256 at 280cdc2 `4b465cd3…5be2` (now `373b15c0189b38139fbf462c36b6c1df8ac08afb9bd81465bb3a668f00a285df` at 0.0.4); `font/REiO-Script-Attested.ttf` at 280cdc2 `6ead25c6…c223` (now `c2c442dc2629fd127d04bed50e7ea8a4ab42b642d579d11ff75448d4262b25a0`) |

## Observed CSV structure (this commit only)

Header, 17 columns:
`codepoint,glyph,row,col,row_group,row_in_group,col_group,col_in_group,attested_in_speech,has_ink,typing_code,place_code,place_name,place_family,manner,manner_code,voicing`

Measured: 2,268 data rows; codepoints `U+E000`..`U+E8DB`, all unique; typing codes all unique;
`attested_in_speech` yes=566, no=1,702; `has_ink` yes for all rows; `voicing` voiced=1,134, voiceless=1,134;
63 distinct place names, 18 distinct manners. This matches upstream's claims; these are observations, not constants.

Font cmap (fontTools): complete font maps 2,269 codepoints (space + `U+E000`..`U+E8DB`); attested font maps 567 (space + 566 PUA, highest `U+E879`). Compared: the attested font's non-space codepoints equal exactly the CSV's `attested_in_speech=yes` set (566, zero differences).

## Semantics: what is not established

- **Voicing is inferred.** Upstream `docs/question.md` item 1: the first row of each pair was labelled voiced from weak evidence. The `voicing` column is an unconfirmed editorial label; the importer must carry it as such, not as fact.
- Upstream reports the legend grid is undecoded (item 2) and the source of the "attested" set is unknown (item 5).
- Labels are Canepari place/manner names assigned by counting, not a glyph-to-canIPA table (item 4). **No IPA mapping exists in the data**; none may be invented.
- The CSV has only consonant-style place/manner/voicing; vowel coverage is unknown.
- Name/credit/licence questions (items 6, 7) are open with the designer.

## Questions for the designer (new from this study)

1. Permission to bundle the CSV/fonts, or should the app always require a user-supplied copy?
2. Which `VERSION` is right, and will CSV column names be stable?
3. Is there a glyph-to-IPA/canIPA table that may be used with citation?

## Importer check (2026-12-14)

The core importer (`src/core/dataset.zig`) parsed the upstream CSV at the commit above from a scratch copy outside this repository: 2,268 rows, 566 attested, no errors. This one-off run is not part of `zig build test`, which uses synthetic fixtures only.

## Update 2026-12-15: bundled copy

The owner stated that the script's designer gave permission to publish the script as open source under MIT. The CSV and both fonts at the commit above are now bundled byte for byte in `data/reio-script/` with an MIT `LICENSE` and `PROVENANCE.md`. The "Permissions" row above is historical: upstream's `LICENSE` was changed to MIT in commit `0381fd9` the same day (licence and docs only; the CSV and fonts are unchanged). The fonts were rebuilt in upstream `eee03f6` (0.0.4) so the embedded copyright string says MIT; the bundled fonts are that version.
