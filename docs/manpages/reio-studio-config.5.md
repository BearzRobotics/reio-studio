# NAME

reio-studio-config - RE_iO Studio configuration file

# DESCRIPTION

An optional TOML file read once at start-up by `reio-studio(1)` using toml-zig. The program never writes or creates it. Everything works without it.

# FILES

`$XDG_CONFIG_HOME/reio-studio/config.toml`, or `~/.config/reio-studio/config.toml` when `XDG_CONFIG_HOME` is unset, empty or not an absolute path. On Windows: `%APPDATA%\reio-studio\config.toml` (fallback `%USERPROFILE%\AppData\Roaming\...`); write paths in TOML with forward slashes or doubled backslashes. There is no system-wide file, no `--config` option and no environment override.

# SEARCH PATHS AND PRECEDENCE

Only the one file above is read. For the dataset the order is: command-line operand, then `dataset.path`, then the bundled data. `pdf.font` has no other source. There is nothing to merge.

# FORMAT

    [dataset]
    path = "/home/me/reio/REiO-Script-glyphs.csv"

    [pdf]
    font = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

# KEYS

| Key | Type | Default | Description |
|---|---|---|---|
| `dataset.path` | string, non-empty | unset (bundled data) | Glyph table loaded at start-up (`docs/data/schema.md`) |
| `pdf.font` | string | unset | TrueType file used in PDF export for Text, IPA and Note characters the built-in font cannot draw. Read when an export runs, not at start-up. Must permit embedding (subset) |

# VALIDATION

The file is at most 1 MiB and must be valid TOML within toml-zig's limits. Errors (shown in the window, then the whole file is ignored): `BadToml` (syntax or limits), `WrongType` (a known key has the wrong type), `EmptyPath` (`dataset.path` is empty). Unknown keys and tables are ignored without a message. A missing file is normal. Relative paths resolve against the directory the program was started from; use absolute paths.

# RELOAD AND MIGRATION

No reload: restart the program after editing, except `pdf.font`, which is read at each PDF export. The file has no version field and nothing to migrate.

# EXAMPLES

Use a private glyph table on every start:

    mkdir -p ~/.config/reio-studio
    printf '[dataset]\npath = "%s"\n' "$HOME/reio/table.csv" > ~/.config/reio-studio/config.toml

A command-line operand still wins for that run.

# DIAGNOSTICS

`Config PATH: BadToml: MESSAGE.`, `WrongType`, `EmptyPath`, or `Cannot read config PATH: REASON.` appear in the window. The remedy is to fix the file; retry is safe.

# SEE ALSO

`reio-studio(1)`, `reio-cli(1)` (also reads `dataset.path`; a bad file is an error there), `docs/user/troubleshooting.md`

# VERSION

Describes reio-studio 0.0.0, 2026-12-15. Licence: see `reio-studio(1)`.
