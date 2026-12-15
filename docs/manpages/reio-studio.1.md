# NAME

reio-studio - explore, compare and transcribe sounds of the RE_iO script (pre-alpha)

# SYNOPSIS

    reio-studio [-h | --help] [-V | --version]

    reio-studio [DATASET.csv]

# DESCRIPTION

Starts the graphical program. It has four tabs: **Explorer** (SPECS 7.1, partial), **Transcription** (SPECS 7.3, partial; see `docs/user/transcription.md` and `reio-transcript(5)`), **Atlas** (SPECS 7.2, partial; see `docs/user/sound-atlas.md`) and **Dictionary** (SPECS 7.4; see `docs/user/dictionary.md` and `reio-dictionary(5)`).

## Explorer

The sound explorer. With a dataset loaded it shows:

- a summary line and two reminders: the attested flags are upstream's assertion, and the voicing labels are upstream's unconfirmed inference. No IPA mappings exist;
- a search box and four drop-down filters (place, manner, voicing, attested), combined with AND;
- the list of matching sounds (codepoint, typing code, place / manner / voicing, "[attested]") and "Showing N of M";
- a detail pane for the selected sound, with its glyph when the font "RE_iO Script" is installed (otherwise a notice says so and the text description is still complete);
- under the description, three "related sounds" lines: sounds that share the other two of place, manner and voicing but differ in this one (at most 6 listed, then "and N more"; "none in this dataset" if there are none). Nothing is chosen for you;
- **Copy glyph** and **Copy description** (to the clipboard), **Pin for comparison** and **Unpin**. While a sound is pinned, selecting another shows which of place, manner, voicing and attested flag differ.

Search is a case-insensitive substring match on place, manner, voicing, typing code, glyph id and place code, and on the codepoint written `U+E000` or `e000`. Queries are cut at 256 bytes.

If a dataset you named could not be loaded, the window says "No dataset loaded" and why. There is no File > Open yet: the dataset is chosen at start-up. The program does not use the network and changes no desktop setting; it follows the GTK system theme.

# OPTIONS

-h, --help
: Print usage to standard output and exit with status 0. Opens no window and needs no display.

-V, --version
: Print `reio-studio VERSION` to standard output and exit with status 0. Needs no display.

DATASET.csv
: Optional local file in the upstream 17-column glyph-table format (see `docs/data/upstream-reio-script.md`). Overrides `dataset.path` from the configuration file. With neither, the bundled RE_iO Script data (upstream v0.0.4, MIT, see `data/reio-script/PROVENANCE.md`) is used. At most one operand. Read once, at most 16 MiB and 100,000 rows; UTF-8 required. Any invalid row rejects the whole file, and the window shows the record number, field and reason. Nothing is written or downloaded.

Any other argument is an error: a message goes to standard error and the exit status is 2. Arguments are checked before GTK starts. Options are not combinable and take no values.

# EXIT STATUS

| Status | Meaning |
|---|---|
| 0 | Normal exit, or help or version was printed |
| 2 | Unknown argument |
| other | GTK application status (for example, no display available) |

# CONFIGURATION

`$XDG_CONFIG_HOME/reio-studio/config.toml` (default `~/.config/reio-studio/config.toml`), TOML read with toml-zig, read at start-up (with an operand, only `dataset.path` is overridden). A missing file is fine. A malformed file or wrong type is reported in the window and ignored; the program does not rewrite it.

    [dataset]
    path = "/home/me/reio/REiO-Script-glyphs.csv"

| Key | Type | Meaning |
|---|---|---|
| `dataset.path` | string | Local CSV to load at start-up. Must not be empty. Unknown keys are ignored. |
| `pdf.font` | string | TrueType font file used for Text, IPA and Note characters outside WinAnsi in PDF export. Optional. Read when the export runs; an unreadable file is reported in the window. |

# FILES

`~/.cache/reio-studio/REiO-Script.ttf` (or `$XDG_CACHE_HOME/reio-studio/`): at every start the program writes its bundled copy of the font here and registers it with fontconfig for its own process only. Nothing is installed system-wide and no desktop setting changes. The file is a derived copy and may be deleted; it is recreated on the next start. If it cannot be written, a message goes to standard error, glyphs may not display, and the window shows the missing-font notice.

`~/.local/share/reio-studio/dictionary.json` (or `$XDG_DATA_HOME/reio-studio/`): the dictionary store, rewritten atomically after every change. Never overwritten if it exists but cannot be read. See `reio-dictionary(5)`.

# ENVIRONMENT

`XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_CACHE_HOME` and `HOME` locate the configuration file, dictionary store and font cache (a relative XDG value is ignored). Standard GTK variables (`DISPLAY`, `WAYLAND_DISPLAY`, `GTK_THEME`) apply.

# EXAMPLES

    reio-studio --version      prints: reio-studio 0.0.0
    reio-studio glyphs.csv     opens the window with the sounds from glyphs.csv

# LIMITATIONS

No dataset selection from the GUI, audio, reviewed articulation text, diagrams, examples, reference recordings, CLI subcommands or project files exist yet. Compare is by pinning, not side by side. Rows and buttons have no custom accessible names beyond GTK's defaults, and keyboard-only use is untested. The whole list is built in memory at start-up. Only `dataset.path` is configurable. See `ai/SPECS.md` for the plan.

# SEE ALSO

`reio-transcript(5)`, `reio-dictionary(5)`,

`docs/architecture.md`, `docs/build.md`

# COPYRIGHT

Copyright (c) 2026 Dakota James Owen Keeler (to be confirmed by the owner).

# LICENSE

GPL-2.0-or-later; the core library `src/core/` is LGPL-2.1-or-later WITH Simple-Library-Usage-exception.

# VERSION

0.0.0
