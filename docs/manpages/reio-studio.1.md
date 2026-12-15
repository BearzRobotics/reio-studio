# NAME

reio-studio - explore, compare and transcribe sounds of the RE_iO script (pre-alpha)

# SYNOPSIS

    reio-studio [-h | --help] [-V | --version]

    reio-studio

# DESCRIPTION

Starts the graphical program. In this pre-alpha build it opens one empty window titled "RE_iO Studio" that reads "no dataset loaded"; no dataset can be loaded from the GUI yet. The window uses the GTK system theme and changes nothing in the desktop settings. The program does not use the network.

# OPTIONS

-h, --help
: Print usage to standard output and exit with status 0. Opens no window and needs no display.

-V, --version
: Print `reio-studio VERSION` to standard output and exit with status 0. Needs no display.

Any other argument is an error: a message goes to standard error and the exit status is 2. Arguments are checked before GTK starts. Options are not combinable and take no values.

# EXIT STATUS

| Status | Meaning |
|---|---|
| 0 | Normal exit, or help or version was printed |
| 2 | Unknown argument |
| other | GTK application status (for example, no display available) |

# ENVIRONMENT

Standard GTK variables (`DISPLAY`, `WAYLAND_DISPLAY`, `GTK_THEME`) apply. None are read by the program itself.

# EXAMPLES

    reio-studio --version      prints: reio-studio 0.0.0

# LIMITATIONS

No configuration files, datasets, CLI subcommands, or project files exist yet. See `ai/SPECS.md` for the plan.

# SEE ALSO

`docs/architecture.md`, `docs/build.md`

# COPYRIGHT

Copyright (c) 2026 Dakota James Owen Keeler (to be confirmed by the owner).

# LICENSE

GPL-2.0-or-later; the core library `src/core/` is LGPL-2.1-or-later WITH Simple-Library-Usage-exception.

# VERSION

0.0.0
