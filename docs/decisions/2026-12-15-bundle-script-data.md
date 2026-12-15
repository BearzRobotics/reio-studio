# 2026-12-15 Bundle the RE_iO Script data and fonts

Status: accepted by the owner's instruction.

- Decision: ship the upstream CSV and fonts (commit `280cdc2`) inside the program, MIT-licensed, as the default dataset and font.
- Basis: the owner reports the designer's permission to publish under MIT. This supersedes the earlier "local assets only" rule in `ai/SPECS.md` section 3 for these files; SPECS itself was not edited and should be updated by the owner.
- Alternatives: keep requiring user-supplied copies (rejected by the owner).
- Consequences: the program works out of the box; the licence of the bundled files (MIT) differs from the program (GPL-2.0-or-later) and core (LGPL); the upstream repo's LICENSE was updated to MIT (`0381fd9`) but the fonts' embedded copyright string still needs a rebuild; a newer upstream revision needs a deliberate re-import with a new provenance record, never a silent replacement.
- A command-line operand or `dataset.path` still overrides the bundled dataset.
