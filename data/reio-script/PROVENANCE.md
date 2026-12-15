# Bundled RE_iO Script data and fonts

| Field | Value |
|---|---|
| Source | https://github.com/BearzRobotics/reio-script |
| Commit | data and fonts as of `280cdc28365512a611ba438993318b6674517efd` (2026-11-20). Upstream's newest commit, `0381fd9` (2026-12-15), only changes the licence and docs; these three files are unchanged by it. |
| Version | upstream README/CHANGELOG: 0.0.3 (its `VERSION` file says 0.0.1; unresolved) |
| Files | `REiO-Script-glyphs.csv`, `REiO-Script.ttf`, `REiO-Script-Attested.ttf`, copied byte for byte |
| License | MIT (`LICENSE` here). Basis: the repository owner stated on 2026-12-15 that the script's designer gave permission to publish it as open source under MIT. |
| Review status | Unreviewed draft per upstream (labels, voicing order and typing codes may change) |

Checksums (sha256):

    65abadabf719e237446d7f86965fef0036fc129e26b4326a60fbe60b42c3fe99  REiO-Script-glyphs.csv
    4b465cd30a080ae35ddac4b3b8f40de2e1ed2af601613c71e6a129d96b1b5be2  REiO-Script.ttf
    6ead25c60c8c819adf1f993e823813a25df49977a8c722aa4f303e4aec37c223  REiO-Script-Attested.ttf

## Open items

- Upstream's `LICENSE` was changed to MIT in commit `0381fd9` (2026-12-15), so it now matches. The permission rests on the owner's statement, not a signed grant. The fonts' embedded copyright string still says "All rights reserved" until upstream rebuilds them; the font files here are unmodified.
- The designer's name for the copyright line was not given; "the author(s) of RE_iO Script" follows upstream's wording.
- The phonetic classification the charts are based on is Luciano Canepari's (*La Fonetica naturale, con IPA*), which stays his. The charts and PDFs are not bundled. This project does not imply his endorsement.
- This license covers only the files in this directory. The program code is GPL-2.0-or-later and `src/core/` is LGPL-2.1-or-later (see `README.md`).
