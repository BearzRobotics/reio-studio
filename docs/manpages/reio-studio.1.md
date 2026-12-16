# NAME

reio-studio - explore, compare and transcribe sounds of the RE_iO script (pre-alpha)

# SYNOPSIS

    reio-studio [-h | --help] [-V | --version]

    reio-studio [DATASET.csv]

# DESCRIPTION

Starts the graphical program for people who want to look up sounds of the RE_iO script, compare them by property, write transcripts, and keep a word list. It works offline, reads a glyph table (the bundled one unless you name another), and does not use the network. It does not convert between writing systems: no IPA mapping exists in the data, and nothing here is reviewed by the script's designer.

The window has seven tabs. Details for each are in the user guide pages named below.

| Tab | Purpose | Guide |
|---|---|---|
| Explorer | Search and filter sounds, see related sounds, pin one to compare, copy | `docs/user/sound-explorer.md` |
| Transcription | Four-track transcripts, glyph and typing-code insertion, find, undo/redo, export text, CSV and PDF | `docs/user/transcription.md`, `reio-transcript(5)` |
| Atlas | Grid of sounds by manner and place family; lists the sounds of a cell and says what material is missing | `docs/user/sound-atlas.md` |
| Characters | Character map: every glyph of the font in a searchable grid; copy a glyph, its code point or its typing code, or gather several in a Copy box | `docs/user/characters.md` |
| Practice | Three text exercises (identify the glyph, compare two sounds, type the typing code) with retry and explanations; session counts only | `docs/user/practice.md` |
| Audio | Play clips (none are included) and your own recordings; record from the microphone on an explicit press; every clip shows author, source and licence | `docs/user/audio.md`, `reio-clips(5)` |
| Dictionary | Own word entries with several pronunciations; import with preview | `docs/user/dictionary.md`, `reio-dictionary(5)` |

## Explorer details

With a dataset loaded the Explorer shows: a summary line with two reminders (attested flags are upstream's assertion, voicing labels are upstream's unconfirmed inference, no IPA mappings exist); a search box and four drop-down filters (place, manner, voicing, attested) combined with AND; the matching sounds ("[attested]" tags and "Showing N of M"); a detail pane for the selected sound (its glyph when the font "RE_iO Script" is usable, otherwise a notice, and the text description is always complete); three "related sounds" lines (sounds sharing the other two of place, manner and voicing; at most 6 listed, then "and N more"; "none in this dataset" if none); **Copy glyph**, **Copy description**, **Pin for comparison** and **Unpin**. While a sound is pinned, selecting another shows which of place, manner, voicing and attested differ.

Search is a case-insensitive (ASCII) substring match on place, manner, voicing, typing code, glyph id and place code, and on the codepoint written `U+E000` or `e000`. Queries are cut at 256 bytes.

If a dataset you named cannot be loaded, the window says "No dataset loaded" and why; the other tabs are not built. There is no File > Open for datasets: it is chosen at start-up. The program follows the GTK system theme (`docs/user/theming.md`).

# CONVENTIONS

Literal text is shown in monospace. DATASET.csv is a placeholder for a path. Paths are case sensitive. `~` means the home directory.

# OPTIONS

-h, --help
: Print usage to standard output and exit with status 0. Opens no window, needs no display, reads no file, writes no file.

-V, --version
: Print `reio-studio VERSION` to standard output and exit with status 0. Same guarantees as `--help`.

DATASET.csv
: Optional local file in the glyph-table format of `docs/data/schema.md`. Overrides `dataset.path` from the configuration file. With neither, the bundled RE_iO Script data (upstream v0.0.4, MIT, `data/reio-script/PROVENANCE.md`) is used. At most one operand; read once; at most 16 MiB and 100,000 rows; UTF-8 required. Any invalid row rejects the whole file and the window shows the record number, field and reason. Nothing is written or downloaded. A file named `-h` or `-V` cannot be given as an operand (`./-h` works).

On Windows the program is a GUI-subsystem program: no console window opens, `--help` and `--version` write to the console of the command window they were typed in (or to the redirected standard output), and messages the program sends to standard error are not visible. Verified in a Windows 11 virtual machine (`docs/windows.md`).

Options are not combinable, take no values, and are checked before GTK starts. There is no `--` handling and no verbose, quiet, colour or config-path option. Precedence for the dataset: operand, then `dataset.path`, then the bundled data.

# INPUT

The glyph table (`docs/data/schema.md`), `config.toml` (`reio-studio-config(5)`), transcript projects (`reio-transcript(5)`) and dictionaries (`reio-dictionary(5)`). Standard input is not read.

# OUTPUT

Standard output: only the `--help` and `--version` text. Standard error: unknown-argument errors, a failure to write the font cache copy, and "cannot build the view" if the main view could not be created. Messages about data, files and edits appear in the window's status lines, not on the terminal.

# EXIT STATUS

| Status | Meaning |
|---|---|
| 0 | Normal exit, or help or version printed. Also the status of a second launch that handed over to a running instance |
| 1 | The main view could not be built |
| 2 | Unknown argument or more than one operand |
| other nonzero | GTK application status (for example no display) |
| 128+n | Terminated by signal n; see SIGNALS |

A dataset or config problem does not change the exit status: the window opens and says what is wrong.

# ENVIRONMENT

`XDG_CONFIG_HOME`
: Config directory; a value that is empty or not absolute is ignored. Fallback `~/.config`.

`XDG_DATA_HOME`
: Dictionary store directory. Fallback `~/.local/share`.

`XDG_CACHE_HOME`
: Font cache directory. Fallback `~/.cache`.

`REIO_STUDIO_AUDIO`
: Only the value `null` is recognised: playback plays nothing and recording captures silence (for tests without sound hardware). Not for normal use.

`HOME`
: Fallback base for the above. If unset and no XDG value applies, no config is read, the dictionary has no store (changes are not kept, the window says so) and the font cannot be cached.

On Windows `APPDATA` and `LOCALAPPDATA` (fallback `USERPROFILE`) replace the XDG variables; `HOME` and XDG are not used there. `DISPLAY`, `WAYLAND_DISPLAY`, `GTK_THEME`, and other standard GTK variables apply through GTK. No variable is specific to the program, and no `NO_COLOR` or logging variable exists.

# FILES

`~/.config/reio-studio/config.toml` (Windows: `%APPDATA%\reio-studio\config.toml`)
: Optional configuration, read at start-up, never written. See `reio-studio-config(5)`.

`~/.local/share/reio-studio/dictionary.json` (Windows: `%APPDATA%\reio-studio\dictionary.json`)
: Dictionary store, rewritten atomically after every change; created on first save. Not overwritten if it exists but is unreadable. See `reio-dictionary(5)`. Back it up by copying it.

`~/.cache/reio-studio/REiO-Script.ttf` (Windows: `%LOCALAPPDATA%\reio-studio\cache\REiO-Script.ttf`)
: Derived copy of the bundled font, rewritten at every start and registered for this process only (fontconfig on Linux; a GDI private font on Windows, unverified). Nothing is installed system-wide. Disposable; recreated on the next start. If it cannot be written a message goes to standard error and the window shows the missing-font notice.

`~/.local/share/reio-studio/recordings/` and `.../clips/` (Windows: `%LOCALAPPDATA%\reio-studio\recordings\` and `\clips\`)
: Your recordings and the clips you added, each folder with WAV files and a `library.json` manifest (`reio-clips(5)`). Created when the program starts. Recordings are written only when you stop recording; nothing is ever deleted except by you. Folders can be moved with `audio.recordings_dir` and `audio.clips_dir`.

`PREFIX/share/reio-studio/help/`, `PREFIX/share/doc/reio-studio/`, `PREFIX/share/applications/`, `PREFIX/share/icons/hicolor/`
: Installed with `zig build --prefix PREFIX` (see `docs/build.md`): these manuals as Markdown, the documentation tree, the desktop entry and the icon. Read-only; the program does not read them at run time.

Files you choose (transcript projects, exports, imports, datasets) are accessed only through your actions. Permissions of new files follow your umask.

# CONFIGURATION

See `reio-studio-config(5)`. Keys: `dataset.path`, `pdf.font`.

# EXAMPLES

Run with the bundled data:

    reio-studio

Use another glyph table (a path with spaces, quoted):

    reio-studio "/home/me/my tables/glyphs.csv"

Check the version in a script, with no display:

    reio-studio --version        # prints: reio-studio 0.0.2

Use a table with a name that starts with a dash:

    reio-studio ./-table.csv

# DIAGNOSTICS

`reio-studio: unknown argument 'X'` (status 2)
: Mistyped option or a second operand. Run `reio-studio --help`.

Window: `No dataset loaded. Cannot read PATH: REASON`
: The operand or `dataset.path` cannot be read. The file is only read. Fix the path or drop it to use the bundled data.

Window: `SOURCE rejected (ERROR): record N, field 'F': REASON`
: The table is invalid (`docs/data/schema.md`). Nothing was loaded; retry is safe.

Window: `Config PATH: BadToml|WrongType|EmptyPath: …`
: Bad configuration, ignored. Fix the line; the file is never rewritten.

`reio-studio: cannot create DIR: …; glyphs may not display`
: The font cache copy failed (standard error). Make the directory writable or install the font yourself.

More messages and remedies: `docs/user/troubleshooting.md`.

# SECURITY CONSIDERATIONS

All input files are untrusted data and are parsed with size limits (datasets 16 MiB, projects and the application's file reads 8 MiB, config 1 MiB) and strict validation; a bad file is rejected whole. Nothing is executed, no shell is invoked, and there is no network code. File dialogs are GTK's and may use desktop portals. Symbolic links in paths you choose are followed by the operating system as usual. The program writes the font cache copy to a fixed name in your cache directory and your files through temporary files in the destination directory, then renames them. Run it as an ordinary user; it needs no privilege. No security audit has been done.

# PRIVACY

No telemetry, no network access, no logging to files. Data you enter stays in files you save and in the dictionary store. Hostnames, user names and file contents are not collected or sent. Future audio recording (not implemented) is planned to be explicit-action only.

# RESOURCE USAGE

Measured once on 2026-12-15 (debug build, X11, bundled data, idle after start): about 181 MB resident, 25 threads (GTK's), 14 open file descriptors. Release-build and worst-case figures were not measured. The whole dataset and the list rows are built in memory at start-up (2,268 rows). Disk: the font cache copy (about 0.9 MB) and your files.

# CONCURRENCY AND ATOMICITY

A second launch while one is running exits with status 0 and leaves the first window running (observed; GTK single-instance behaviour; an operand given to the second launch is ignored). Saves, exports and dictionary writes go to a temporary file, are flushed, then renamed over the destination, so a failure leaves the old file intact. Two programs writing the same project file at the same time are not coordinated; the last rename wins. Unsaved transcript changes are lost if the program is killed; the dictionary is stored after every change.

# SIGNALS

| Signal | Behavior |
|---|---|
| SIGINT, SIGTERM, SIGHUP | No handlers are installed. The process terminates by the default action (observed 2026-12-15: each of the three ended the process, reported as terminated by that signal). Unsaved transcript changes are lost; stored dictionary entries are not |

# NETWORK

None. The program does not open network connections. The bundled data and font are embedded. Offline use needs no setup.

# COMPATIBILITY

Platforms: developed and observed on Linux x86_64 with GTK 4.22 under X11 only. Wayland and other architectures were not tested. Needs GTK 4 and fontconfig at run time on Linux. Windows is a target (`docs/windows.md`): the non-GUI code is verified under Wine, but this GUI has not been built or run on Windows.

Standards: XDG Base Directory for config, data and cache locations. No other compliance is claimed.

Stability: pre-alpha. Command syntax, file formats (`reio-transcript(5)`, `reio-dictionary(5)`, `reio-clips(5)`) and config keys may change; format versions are explicit and old versions are rejected, not guessed at.

# LIMITATIONS

No dataset chooser in the GUI, no bundled audio and no audio-based exercises (practice is text only), no device chooser, no reviewed articulation text, diagrams, examples, reference recordings or citations (the Atlas says so), no IPA mappings. The separate `reio-cli(1)` covers command-line lookups. Compare is by pinning, not side by side. Rows and buttons have no custom accessible names beyond GTK's defaults; keyboard-only use and screen readers are untested. All file work runs on the main thread. Only `dataset.path` and `pdf.font` are configurable. There are no custom keyboard shortcuts; see `docs/user/getting-started.md`.

# TROUBLESHOOTING

See `docs/user/troubleshooting.md`.

# SEE ALSO

`reio-cli(1)`, `reio-studio-config(5)`, `reio-transcript(5)`, `reio-dictionary(5)`, `reio-clips(5)`, `reio-studio(7)`

`docs/architecture.md`, `docs/build.md`, `docs/user/README.md`

# AUTHOR

Project contributors.

# COPYRIGHT

Copyright (c) 2026 Dakota James Owen Keeler. SPDX-License-Identifier: GPL-2.0-or-later (the name is taken from the owner's other repositories and was not separately confirmed).

# LICENSE

GPL-2.0-or-later (`LICENSE`); `src/core/` is LGPL-2.1-or-later WITH Simple-Library-Usage-exception (`LICENSE.LGPL`); bundled script data and fonts are MIT (`data/reio-script/LICENSE`).

# AVAILABILITY

Source: no public repository or issue tracker is configured for this program yet (the local git repository has no remote). Upstream data and font: https://github.com/BearzRobotics/reio-script . Report problems to the maintainer until a tracker exists.

# VERSION

This manual describes reio-studio 0.0.2 as of 2026-12-15 (the version string printed by `--version`; 0.0.1 and 0.0.2 are pre-releases).
