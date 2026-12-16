# Practice

Purpose: rehearse the loaded glyph table's labels (place, manner, voicing, glyph, typing code) with short questions. It is not a test of reviewed phonetics: the table is an unreviewed upstream draft, and every question and explanation is assembled from that table's fields. There is no audio, no microphone use and no pronunciation scoring.

Open the **Practice** tab. Prerequisite: none beyond the loaded table; the RE_iO Script font makes the glyphs visible (see `troubleshooting.md`).

## Exercises

| Exercise | You see | You do |
|---|---|---|
| Identify the glyph | place, manner and voicing of a sound | press the one glyph (of four) that is that sound |
| Compare two sounds | sound A described in words; sound B as a glyph | press `place`, `manner` or `voicing`: the one property in which B differs from A (they differ in exactly one). Look B up in the Explorer if you need to |
| Type the typing code | place, manner and voicing | type the sound's typing code (for example `d231`) and press **Check** or Enter. Surrounding spaces are ignored; case matters |

## Steps

1. Choose an exercise in the **Exercise** list. A question appears at once.
2. Optionally tick **Attested sounds only** (upstream's flag; applies to the next question).
3. Answer. A wrong answer says "Not quite. Try again, or press Show answer." and you can retry as often as you like. A correct answer says "Correct." and explains the sound.
4. **Show answer** reveals the answer and explanation; that question then gets no credit.
5. **New question** draws another. Changing the exercise also draws one.

## The counts

The line at the bottom reads "N question(s) shown, M solved at the first try". It counts only your answers to these questions in this session and is not saved. It says nothing about pronunciation.

## Limits and good-to-know

- Questions are random each run. The same question is not guaranteed to come back, and the program does not track what you have seen.
- The explanation repeats the table's labels, including upstream's unconfirmed voicing label. If you disagree with a label, the Explorer shows the same data; the program has no other source.
- If the table is too small (fewer than four sounds, or too few attested sounds), the tab says so instead of making up questions.
- Keyboard: Tab moves between options; Space or Enter presses a button; in the typing exercise Enter in the box presses Check. Keyboard-only use was not tested end to end.
- Audio-based exercises are not implemented. Playing clips and recording yourself are in the Audio tab (`audio.md`), separate from these exercises.

See `glossary.md` for terms and `docs/data/mapping-limitations.md` for what the data does not say.
