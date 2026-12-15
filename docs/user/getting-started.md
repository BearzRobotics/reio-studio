# Getting started (pre-alpha)

RE_iO Studio bundles the RE_iO Script glyph table and font (MIT-licensed, upstream commit 280cdc2; see `data/reio-script/PROVENANCE.md`), so it works with no setup:

    reio-studio

The font is made available to the program itself only (a copy in `~/.cache/reio-studio/`); nothing is installed system-wide. To use your own glyph table instead, or a newer upstream revision, see the next step. The bundled data is an unreviewed upstream draft.

## 2. Use the font in other programs (optional)

To use the glyphs elsewhere, copy `data/reio-script/REiO-Script.ttf` to `~/.local/share/fonts/` and run `fc-cache -f`.

## 3. Use a different dataset (optional)

    reio-studio /path/to/REiO-Script-glyphs.csv

or set the file once in `~/.config/reio-studio/config.toml`:

    [dataset]
    path = "/path/to/REiO-Script-glyphs.csv"

An argument overrides the config file. If the file is rejected, the window names the record, field and reason; nothing is partly loaded.

## Troubleshooting

| You see | Cause | What to do |
|---|---|---|
| "No dataset loaded. Cannot read ..." | Wrong path or no permission | Check the path; it is read only, never modified |
| "rejected (...): record N, field ..." | The CSV differs from the expected format | Fix or re-export that record; the header must match the studied upstream revision exactly |
| Font notice | The cache copy could not be written (see the message on standard error) | Make `~/.cache/reio-studio/` writable, or install the font as in step 2 |
| "Config ...: BadToml" / "WrongType" | Mistake in config.toml | Fix the line shown; the file is never rewritten |
