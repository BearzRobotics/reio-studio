# Glossary and synonyms

Plain-language meanings first. Terms in *italics* after a dash are synonyms you might search for.

| Term | Meaning in this program | Also searched as |
|---|---|---|
| **sound** | One entry in the glyph table: a consonant-like speech sound with a place, manner and voicing label | phone, segment, phoneme (see note) |
| **glyph** | The drawn RE_iO symbol for a sound. In text it is a single private-use character such as `U+E000` | symbol, character, letter, sign |
| **RE_iO script** | The writing system designed for these sounds. The program shows the designer's script and upstream's labels | REiO, RE_iO Script |
| **articulation** | How and where in the mouth and throat a sound is made | production, how a sound is made |
| **place (of articulation)** | Where the sound is made, for example at the lips (bilabial) or the teeth (dental) | position, point of articulation |
| **place family** | A broader group of places (for example Dental); the Atlas columns | place group |
| **manner (of articulation)** | How the air is shaped: stopped, let through a narrow gap, through the nose, and so on | way of articulation, type |
| **voicing** | Whether the vocal cords vibrate (voiced) or not (voiceless). Here it is upstream's unconfirmed label | voiced, voiceless, vocal cords |
| **attested** | Upstream marks the sound as found in human speech. A source claim, not checked here | found in speech, real, occurring |
| **pronunciation** | How a word is said. In the Dictionary, one or more lines you type: `ipa:`, `reio:` or `other:` | how to say, reading |
| **transcription** | Writing speech down as symbols. In the Transcription tab it is your own input in four tracks | notation, writing down |
| **phonetic transcription** | Records the actual sound, usually in square brackets, such as `[pʰ]` | narrow transcription |
| **phonemic transcription** | Records only the distinctions a language uses, usually in slashes, such as `/p/` | broad transcription |
| **character map (charmap)** | A tool that lists the characters of a font so you can pick and copy them. The Characters tab is one for the RE_iO Script font (`characters.md`) | charmap, special characters, symbol picker, insert symbol, copy glyph |
| **code point** | The number Unicode gives a character, written `U+E000`. Every RE_iO glyph has one in the private use area | Unicode number, hex code, codepoint |
| **IPA** | International Phonetic Alphabet. The program has no IPA mappings for RE_iO glyphs; IPA text is yours | phonetic alphabet |
| **typing code** | A short code such as `a111` that stands for one glyph and can be typed instead of the glyph | input code, keyboard code, shortcut |
| **PUA (private use area)** | Unicode range for characters with no standard meaning. RE_iO glyphs live there and only display with the RE_iO Script font | private use, E000 |
| **dataset** | The glyph table (CSV) loaded at start-up | glyph table, CSV, data |
| **segment** | One aligned unit in a transcript across the four tracks | row, line |
| **headword** | The word an entry is filed under in the Dictionary | entry word, lemma |
| **gloss** | A short meaning of a word | translation, definition |
| **imported** | A dictionary entry read from a file; read-only | |
| **Pin / compare** | Keep one sound to see how another differs from it | |

Note on "phoneme": the program does not decide what is a phoneme in any language; it lists sounds and labels only.

## Audio terms

**Clip** (also: recording, sample, sound file)
: One WAV audio file listed in a clip library with its details. A *recording* is a clip you made in this program; a *reference clip* was made by someone else and carries its author, source and licence.

**Clip library**
: A folder with WAV files and a `library.json` manifest (`reio-clips(5)`).

**Not reviewed** (status of a clip-to-sound link)
: Someone claimed the clip shows a given sound; no reviewer has confirmed it. This is the status of every link the program creates.
