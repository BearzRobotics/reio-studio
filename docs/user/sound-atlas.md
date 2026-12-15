# Sound atlas

Purpose: move through the sounds by property. The Atlas tab shows a grid with one row per manner and one column per place family, and each button shows how many sounds the loaded dataset has in that cell.

The grid is built only from the dataset's own fields (`manner`, `place_family`). It is not a phonetic chart and nothing is inferred from where a glyph sits in the original chart.

## Steps

1. Open the **Atlas** tab. Optionally choose a **voicing label** (upstream's label, which the designer has not confirmed) to count only those sounds.
2. Press a cell. The sounds in it are listed below with glyph, codepoint, typing code, place name and an `[attested per upstream]` tag where upstream marks the sound attested.
3. Select a sound to see its properties. The panel states what is **not available**: articulation description, diagram, examples, reference recordings and citations. None are bundled, and none are invented.
4. The selected sound is also the one **Insert selected sound** uses in the Transcription tab.

## Good to know

- The list under the grid is the accessible alternative: every cell's content is available as text, and cells have tooltips with their counts. Empty cells are disabled.
- "Attested" is upstream's assertion in the data, not verified here. "Review status" is always "not reviewed": no reviewed data is bundled.
- The Explorer's highlighted row does not follow a selection made in the Atlas.
