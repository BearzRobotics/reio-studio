# NAME

reio-studio - explore, compare and transcribe sounds of the RE_iO script (pre-alpha)

# SYNOPSIS

    reio-studio [-h | --help] [-V | --version]

    reio-studio [DATASET.csv]

# DESCRIPTION

Starts the graphical program. In this pre-alpha build it opens one window titled "RE_iO Studio". If a dataset was given it lists every sound (codepoint, typing code, place, manner, voicing, and an "[attested]" mark) and a summary line; otherwise, or if loading failed, it says "No dataset loaded" and why. There is no File > Open yet: the dataset is chosen at start-up. Glyphs are not drawn yet. The window uses the GTK system theme and changes nothing in the desktop settings. The program does not use the network.

# OPTIONS

-h, --help
: Print usage to standard output and exit with status 0. Opens no window and needs no display.

-V, --version
: Print `reio-studio VERSION` to standard output and exit with status 0. Needs no display.

DATASET.csv
: Optional local file in the upstream 17-column glyph-table format (see `docs/data/upstream-reio-script.md`). Overrides `dataset.path` from the configuration file. At most one operand. Read once, at most 16 MiB and 100,000 rows; UTF-8 required. Any invalid row rejects the whole file, and the window shows the record number, field and reason. Nothing is written or downloaded.

Any other argument is an error: a message goes to standard error and the exit status is 2. Arguments are checked before GTK starts. Options are not combinable and take no values.

# EXIT STATUS

| Status | Meaning |
|---|---|
| 0 | Normal exit, or help or version was printed |
| 2 | Unknown argument |
| other | GTK application status (for example, no display available) |

# CONFIGURATION

`$XDG_CONFIG_HOME/reio-studio/config.toml` (default `~/.config/reio-studio/config.toml`), TOML read with toml-zig, only when no operand is given. A missing file is fine. A malformed file or wrong type is reported in the window and ignored; the program does not rewrite it.

    [dataset]
    path = "/home/me/reio/REiO-Script-glyphs.csv"

| Key | Type | Meaning |
|---|---|---|
| `dataset.path` | string | Local CSV to load at start-up. Must not be empty. Unknown keys are ignored. |

# ENVIRONMENT

`XDG_CONFIG_HOME` and `HOME` locate the configuration file (a relative `XDG_CONFIG_HOME` is ignored). Standard GTK variables (`DISPLAY`, `WAYLAND_DISPLAY`, `GTK_THEME`) apply.

# EXAMPLES

    reio-studio --version      prints: reio-studio 0.0.0
    reio-studio glyphs.csv     opens the window with the sounds from glyphs.csv

# LIMITATIONS

No dataset selection from the GUI, search, filtering, comparison, glyph rendering, CLI subcommands or project files exist yet. Only `dataset.path` is configurable. See `ai/SPECS.md` for the plan.

# SEE ALSO

`docs/architecture.md`, `docs/build.md`

# COPYRIGHT

Copyright (c) 2026 Dakota James Owen Keeler (to be confirmed by the owner).

# LICENSE

GPL-2.0-or-later; the core library `src/core/` is LGPL-2.1-or-later WITH Simple-Library-Usage-exception.

# VERSION

0.0.0
