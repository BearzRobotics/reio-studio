# NAME

reio-studio - overview of the RE_iO Studio documentation and data model

# DESCRIPTION

RE_iO Studio is a desktop program for looking up, comparing, transcribing and listing sounds of the RE_iO script. This page is a map; each topic has its own page.

```text
  glyph table (CSV) --> Explorer / Atlas --> selected sound
                                                  |
                      typing codes ---------------+--> Transcription --> project, text, CSV, PDF
                                                  
  your words ------------------------------------> Dictionary ---------> dictionary.json
```

Arrows are data flow: the glyph table is the only reference data; transcripts and dictionary entries are your own input.

# WHAT THE DATA IS AND IS NOT

The table is the script designer's upstream draft, bundled under the MIT licence. Place and manner names, voicing labels and attested flags are upstream's labels; none is reviewed and there are no IPA mappings (`docs/data/mapping-limitations.md`).

# PAGES

| Page | Topic |
|---|---|
| `reio-studio(1)` | The program, options, exit status, files |
| `reio-cli(1)` | Command-line lookups (experimental) |
| `reio-studio-config(5)` | Configuration file |
| `reio-transcript(5)` | Transcript project format |
| `reio-dictionary(5)` | Dictionary format and import rules |
| `reio-clips(5)` | Clip library manifest: recordings and clips with provenance |
| `docs/user/` | Task guides (explorer, atlas, transcription, practice, dictionary, command line), glossary, theming, troubleshooting |
| `docs/data/` | Dataset schema, provenance, review, limits, migration, permissions |
| `docs/architecture.md`, `docs/build.md` | Structure, build and tests |

# SEE ALSO

`reio-studio(1)`, `reio-cli(1)`, `reio-studio-config(5)`, `reio-transcript(5)`, `reio-dictionary(5)`
