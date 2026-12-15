# Mapping limitations

What the program can and cannot tell you about a sound.

- **No IPA mapping exists.** The dataset has no glyph-to-IPA table, so the program shows none and searches none. IPA you type in the Transcription or Dictionary tab is your own input and is never checked against RE_iO glyphs.
- **Phonetic versus phonemic.** The program records neither claim for you. A transcript track or dictionary pronunciation labelled `ipa` is whatever you typed; write it in brackets or slashes yourself if you need that distinction.
- **Place and manner names** are Canepari's terms as assigned by upstream by counting chart positions. They are not derived from audio.
- **Voicing** is upstream's unconfirmed inference for each row pair.
- **Attested** is upstream's flag, not independently verified. "Not attested" does not mean impossible.
- **Coverage.** The table has only place, manner and voicing columns. Whether vowels or other sounds are covered is unknown.
- **Chart geometry** (`row`, `col`, groups) is stored but never used to make claims; the Atlas groups only by named fields.
- **The script versus the phonetics.** The glyphs are the designer's script; the place/manner classification comes from Canepari's work as cited by upstream. The program does not separate these further.
- **Typing codes** are resolved only through the loaded table; an unknown code stays as typed and is reported.
- **Related sounds** are those sharing two of place, manner and voicing and differing in the third. They are not claimed to be phonetically similar.

Source and revision of the bundled data: `data/reio-script/PROVENANCE.md` and `upstream-reio-script.md`.
