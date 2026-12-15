# Getting started (pre-alpha)

RE_iO Studio does not ship the RE_iO script's data or fonts: they are all rights reserved by their designer, so you supply your own authorized copies.

## 1. Get the files

You need the glyph table (`REiO-Script-glyphs.csv`, the upstream 17-column format; see `docs/data/upstream-reio-script.md`) and, to see glyphs, the font **RE_iO Script**. Check you have permission to use them.

## 2. Install the font (optional but recommended)

Copy `REiO-Script.ttf` to `~/.local/share/fonts/`, run `fc-cache -f`, and restart the program. Without it the program says so and shows text descriptions only; the glyphs live in the Unicode Private Use Area and no other font draws them.

## 3. Start the program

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
| Font notice | "RE_iO Script" not found by fontconfig | Step 2 |
| "Config ...: BadToml" / "WrongType" | Mistake in config.toml | Fix the line shown; the file is never rewritten |
