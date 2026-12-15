# Bundled RE_iO Script data and fonts

| Field | Value |
|---|---|
| Source | https://github.com/BearzRobotics/reio-script |
| Commit | CSV as of `280cdc28365512a611ba438993318b6674517efd` (2026-11-20, unchanged since); fonts from `eee03f6` (2026-12-15, version 0.0.4), which only rewrote the fonts' name tables. |
| Version | 0.0.4 (upstream `VERSION`, README and CHANGELOG now agree) |
| Files | `REiO-Script-glyphs.csv`, `REiO-Script.ttf`, `REiO-Script-Attested.ttf`, copied byte for byte |
| License | MIT (`LICENSE` here). Basis: the repository owner stated on 2026-12-15 that the script's designer gave permission to publish it as open source under MIT. |
| Review status | Unreviewed draft per upstream (labels, voicing order and typing codes may change) |

Checksums (sha256):

    65abadabf719e237446d7f86965fef0036fc129e26b4326a60fbe60b42c3fe99  REiO-Script-glyphs.csv
    373b15c0189b38139fbf462c36b6c1df8ac08afb9bd81465bb3a668f00a285df  REiO-Script.ttf
    c2c442dc2629fd127d04bed50e7ea8a4ab42b642d579d11ff75448d4262b25a0  REiO-Script-Attested.ttf

## Open items

- Upstream's `LICENSE` was changed to MIT in commit `0381fd9` (2026-12-15), so it now matches. The permission rests on the owner's statement, not a signed grant. The fonts' embedded copyright string now says MIT (upstream 0.0.4); the files here are byte for byte upstream's.
- The designer's name for the copyright line was not given; "the author(s) of RE_iO Script" follows upstream's wording.
- The phonetic classification the charts are based on is Luciano Canepari's (*La Fonetica naturale, con IPA*), which stays his. The charts and PDFs are not bundled. This project does not imply his endorsement.
- This license covers only the files in this directory. The program code is GPL-2.0-or-later and `src/core/` is LGPL-2.1-or-later (see `README.md`).
