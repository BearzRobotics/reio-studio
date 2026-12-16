# Getting started (pre-alpha)

RE_iO Studio bundles the RE_iO Script glyph table and font (MIT-licensed, upstream v0.0.4; see `data/reio-script/PROVENANCE.md`), so it works with no setup:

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

## Keyboard and navigation

The program defines no shortcuts of its own. Standard GTK keys work: **Tab** and **Shift+Tab** move between controls, **Space** or **Enter** presses the focused button, **Ctrl+Page Down** and **Ctrl+Page Up** switch tabs (Ctrl+Page Down was checked; the rest is standard GTK behaviour and was not individually tested). Keyboard-only use of the whole program has not been tested, and screen-reader names are GTK's defaults. Undo and Redo are buttons only; there is no Ctrl+Z.

## Expected result of the first run

A window titled "RE_iO Studio" with seven tabs: Explorer, Transcription, Atlas, Characters, Practice, Audio, Dictionary. The Explorer says "bundled RE_iO Script data (upstream v0.0.4): 2268 sounds, 566 marked attested by upstream …" and "Showing 2268 of 2268 sounds". If the font notice appears instead of glyphs, see `troubleshooting.md`.

## Safe export and the private-use font requirement

RE_iO glyphs are stored and exported as private-use characters (for example `U+E000`). Plain text and CSV exports contain those characters and look like empty boxes anywhere the RE_iO Script font is missing, but the characters are intact and display once the font is installed. A PDF embeds the font, so it displays everywhere. Exports are written atomically to a file you choose and never overwrite anything else.

## Windows

A pre-release Windows download exists (a zip folder, no installer); see `docs/windows.md` for how to use it, what was verified (the command-line tool and the window starting, both under Wine) and what is unverified (everything on real Windows). On Windows the font can be installed by right-clicking `REiO-Script.ttf` and choosing Install.

## Installing or selecting assets

The font and glyph table are bundled (MIT). To use your own table, see step 3 above; to use the font in other programs, step 2. Do not assume you may redistribute files you did not create (`docs/data/asset-permissions.md`).
