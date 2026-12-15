# Sound explorer

Purpose: find a sound by its properties, see how it differs from another, and copy it.

**Search box.** Type part of a place or manner name, a voicing label, a typing code (`a111`), or a codepoint (`U+E000` or `e000`). Case does not matter. Only what the dataset says is searched; there is no IPA search because no IPA mappings exist yet.

**Drop-downs.** Place, manner, voicing, and "All sounds / Attested only / Not attested". All filters combine; "Showing N of M" tells you the result. "Not attested" does not mean impossible: it only means upstream did not mark it.

**Detail.** Select a row to see its glyph (if the font is installed), typing code, place, manner, voicing and attested flag, and the lines for related sounds: the sounds that differ only in place, only in manner, or only in voicing. "None in this dataset" and "and N more" are shown as they are; the program never picks one for you.

**Compare.** Select a sound, press **Pin for comparison**, select another: the line under the description lists which of place, manner, voicing and attested flag differ. **Unpin** clears it.

**Copy.** **Copy glyph** puts the private-use character on the clipboard (it displays only with the font). **Copy description** copies the text line.

## What the labels mean (and do not)

- *Attested* is upstream's flag that a sound is found in human speech. It is a source claim, not independently checked.
- *Voicing* is upstream's inferred label for each row pair, which the designer has not confirmed.
- Place and manner names are Canepari's, assigned by upstream by counting the chart. No IPA equivalents are given.

## Glossary

glyph (symbol) · pronunciation · articulation (how a sound is made) · place (where in the mouth) · manner (how the air is shaped) · voicing (whether the vocal cords vibrate) · transcription (writing sounds down) · attested (marked as found in speech).

## Keyboard and expected results

Tab to the search box and type; the list narrows as you type. Use the arrow keys in the list to move the selection (standard GTK list behaviour; keyboard use of the Explorer was not tested). Pressing **Pin for comparison** then selecting another sound changes the line under the description to "differs in …" or reports no differences. Common mistakes: expecting an IPA search (none exists); reading "Not attested" as "impossible".

See also `glossary.md`, `docs/data/mapping-limitations.md`.
