# NAME

reio-cli - look up RE_iO script sounds from the command line (experimental)

# SYNOPSIS

    reio-cli [-h | --help] [-V | --version]

    reio-cli COMMAND [OPTIONS] [ARGUMENTS]

    reio-cli COMMAND [OPTIONS] -- OPERAND...

# DESCRIPTION

A small headless companion to `reio-studio(1)` for scripts and terminals. It reads a glyph table (the bundled one unless you name another), and validates it, lists and filters sounds, shows one sound, or converts typing codes to glyphs. It opens no window, needs no display, uses no network, and writes no files. It does not convert to or from IPA (no IPA mappings exist) and does not interpret the data beyond the fields the table has.

Syntax and output are **experimental** (see COMPATIBILITY). The output schema carries a version so scripts can detect changes.

# CONVENTIONS

Bold or monospace text is literal. Uppercase words are values you supply. `[x]` is optional, `x...` repeatable. Paths and labels are case sensitive. Options may be written `--name value` or `--name=value`; short options take their value as the next argument (`-d FILE`). Options may appear before or after operands and may not be combined (`-hV` is rejected as an unknown command). `--` ends option parsing; every later argument is an operand, even if it starts with `-`.

# COMMANDS

validate
: Check the glyph table and report its size.
  Usage: `reio-cli validate [-d FILE] [--json]`
  Prints the source, the number of sounds, how many upstream marks attested, and the SHA-256 of the file's bytes (the same checksum transcript projects record). Status 1 with a message on standard error if the table is invalid (`docs/data/schema.md`).

list
: List sounds in table order.
  Usage: `reio-cli list [-d FILE] [--json] [--place NAME] [--manner NAME] [--voicing LABEL] [--attested | --not-attested] [-s TEXT]`
  Filters combine with AND. `--place`, `--manner` and `--voicing` match the label exactly (case sensitive). `--search` is a case-insensitive (ASCII) substring match on place, manner, voicing, typing code, glyph id, place code and codepoint (`U+E000` or `e000`), like the Explorer's search box. No match is not an error.

show
: Show every field of one sound.
  Usage: `reio-cli show [-d FILE] [--json] CODE`
  CODE is a typing code (exact; tried first) or a codepoint `U+` followed by 4 to 6 hex digits (`U+E000`, `u+e000`). Bare hex is not accepted, because many typing codes are also valid hex. Status 1 if nothing matches.

convert
: Replace typing codes with glyphs.
  Usage: `reio-cli convert [-d FILE] [--json] CODES...` or `reio-cli convert [-d FILE] [--json] -`
  Arguments are joined with single spaces. With `-` as the only operand, standard input is read (at most 1 MiB, UTF-8; trailing newlines removed). Each whitespace-separated token that equals a typing code becomes that sound's private-use character; everything else, including whitespace, is kept exactly. Unknown tokens stay as typed, are named on standard error, and the status is 3. The result is only as correct as the table: no check is made that the sounds mean what you intend.

# OPTIONS

-h, --help
: Print help to standard output and exit 0. Before a command it prints the program help; after a command, that command's help. Opens no file, needs no display and no network.

-V, --version
: Print `reio-cli VERSION` to standard output and exit 0. Only valid as the first argument.

-d, --dataset FILE
: Glyph table to read. Replaces the default; see PRECEDENCE. Read once, at most 16 MiB and 100,000 rows.

--json
: Write exactly one line of JSON (see OUTPUT) instead of text. Errors are still plain text on standard error and standard output is empty.

--place NAME, --manner NAME, --voicing LABEL, --attested, --not-attested, -s TEXT, --search TEXT
: Filters of `list`. Using them with another command is a usage error. `--attested` and `--not-attested` cannot be combined. Repeating a value option: the last one wins.

Precedence for the glyph table: `-d`, then `dataset.path` in `reio-studio-config(5)`, then the bundled data (upstream v0.0.4, MIT). Unlike the GUI, a bad config file is an error (status 1), so scripts never silently read different data. `pdf.font` is ignored.

# OPERANDS

CODE
: `show` only; exactly one. See show.

CODES...
: `convert` only; one or more typing codes or text, or the single operand `-`.

`validate` and `list` take no operands.

# INPUT

The glyph table (`docs/data/schema.md`), the config file (`reio-studio-config(5)`), and for `convert -` standard input. All must be UTF-8. A table with any invalid row is rejected whole; nothing is partly read.

# OUTPUT

Standard output: only the requested result, written after the command has finished, so a failed run writes nothing there. Standard error: diagnostics. Lines end in LF. Output is UTF-8; RE_iO glyphs are private-use characters (`U+E000` and up) that need the RE_iO Script font to display.

Ordering is deterministic: `list` follows the table's row order.

## Text formats

`list`: one line per sound, tab separated: `U+E000`, typing code, place name, manner, voicing label, `attested` or `-`. Fields are **not** escaped; a label containing a tab or newline would break the layout, so use `--json` for reliable parsing. `show`: `key: value` lines (codepoint, typing_code, glyph_id, place_code, place_name, place_family, manner, manner_code, voicing, attested, has_ink, chart_position). `validate`: four labelled lines. `convert`: the converted text and a newline.

## JSON (schema_version 1)

One object per run, keys in the order shown, UTF-8, no byte-order mark, strings escaped per JSON. All keys are always present; no value is null.

| Command | Keys |
|---|---|
| all | `schema_version` (integer, 1), `command` (string) |
| validate | `ok` (true), `source` (string: `bundled` or the path), `sounds` (integer), `attested` (integer), `sha256` (64 lowercase hex) |
| list | `source`, `count` (integer), `sounds` (array of objects: `codepoint` `"U+E000"`, `typing_code`, `glyph_id`, `place_name`, `place_family`, `manner`, `voicing`, `attested` boolean) |
| show | `sound` (object: the list fields plus `place_code`, `manner_code`, `has_ink` boolean, and integers `row`, `col`, `row_group`, `row_in_group`, `col_group`, `col_in_group`) |
| convert | `text` (string), `unresolved` (array of strings), `complete` (boolean) |

`voicing` is upstream's unconfirmed label and `attested` is upstream's assertion; the schema does not strengthen either. Future schema versions will increase `schema_version`; fields may be added within a version, so ignore unknown keys.

# EXIT STATUS

| Status | Meaning |
|---|---|
| 0 | Success (including `list` with no matches) |
| 1 | Invalid table or config, unreadable file, `show` code not found, unreadable standard input, internal error |
| 2 | Usage error: unknown command or option, missing value, wrong operands, bad option combination |
| 3 | Partial result: `convert` output written, but some tokens were unknown |
| 128+n | Terminated by signal n |

# ENVIRONMENT

`XDG_CONFIG_HOME`, `HOME` (Linux and other POSIX systems)
: Locate the config file (`$XDG_CONFIG_HOME/reio-studio/config.toml`, else `~/.config/reio-studio/config.toml`; an empty or relative `XDG_CONFIG_HOME` is ignored). Only consulted when `-d` is not given.

`APPDATA`, `USERPROFILE` (Windows)
: Config file `%APPDATA%\reio-studio\config.toml`, else `%USERPROFILE%\AppData\Roaming\reio-studio\config.toml`. XDG variables are not used on Windows. No other variable is read; there is no colour output, so `NO_COLOR` has no effect, and the locale is not consulted.

# FILES

`~/.config/reio-studio/config.toml` (Windows: `%APPDATA%\reio-studio\config.toml`)
: Read-only, optional; only `dataset.path` is used. The program never creates or modifies any file.

# EXAMPLES

Check the bundled table (expected: `OK: bundled`, `sounds: 2268`, `attested (upstream assertion): 566`):

    reio-cli validate

Check your own table in a script, using the exit status:

    if reio-cli validate -d my-table.csv >/dev/null; then echo valid; else echo invalid >&2; fi

List attested stops at the lips as JSON and count them with `jq`:

    reio-cli list --attested --manner Stop --place Bilabial --json | jq .count

Look up one sound:

    reio-cli show a111
    reio-cli show U+E000

Type glyphs by code (the output contains private-use characters):

    reio-cli convert a111 b111
    echo "a111 zzz b111" | reio-cli convert -    # prints the glyphs and zzz; status 3

A table whose name starts with a dash, or a path with spaces:

    reio-cli list -d "/home/me/my tables/glyphs.csv"
    reio-cli convert -- -x

# DIAGNOSTICS

`reio-cli: missing command` / `unknown command 'X'` / `unknown option 'X'` / `option X needs a value` / `'list' takes no arguments` / `'show' needs exactly one CODE` / `'convert' needs at least one code, or '-'` / `filter options are only valid for 'list'` / `--attested and --not-attested cannot be combined`
: Usage errors, followed by `Try 'reio-cli --help'.` Status 2. Fix the command line.

`reio-cli: SOURCE rejected (ERROR): record N, field 'F': REASON`
: The glyph table is invalid (`docs/data/schema.md`). Status 1. Nothing was output.

`reio-cli: cannot read PATH: REASON`
: The `-d` or configured table cannot be opened. Status 1.

`reio-cli: config PATH: BadToml|WrongType|EmptyPath: …` / `cannot read config PATH: …`
: The config file is bad. Status 1. Fix it or give `-d`.

`reio-cli: no sound with typing code or codepoint 'X'`
: `show` found nothing. Status 1.

`reio-cli: unknown typing code(s): A B`
: `convert` kept those tokens as typed. Status 3; stdout still has the result.

`reio-cli: cannot read standard input: …`, `standard input is not valid UTF-8`, `internal error: NAME`
: Status 1.

# SECURITY CONSIDERATIONS

Input files are untrusted data parsed with size limits and strict validation; nothing is executed, no shell is invoked, nothing is written, and there is no network code. Output labels come from the table and are printed unescaped in text mode; do not pass text output to a shell or terminal you do not trust, and use `--json` for machine parsing. Symbolic links are followed as usual. No security audit has been done.

# PRIVACY

No telemetry, no network, no logging, no files written.

# RESOURCE USAGE

Measured on 2026-12-15 (debug build, bundled table): `list` about 0.02 s and 10 MB resident; `list --json` about 0.03 s and 11 MB; `validate` about 0.02 s and 10 MB. Output sizes: `list` 127 KB, `list --json` 421 KB. The whole table and the whole output are held in memory. Standard input is limited to 1 MiB. Worst cases (a 16 MiB table) were not measured.

# CONCURRENCY AND ATOMICITY

Read-only and stateless; any number of instances may run at once. Output is written only after the command finishes, so a failed command leaves standard output empty (standard error may carry the message). A signal during a run ends the process with no files affected.

# SIGNALS

No handlers are installed; SIGINT, SIGTERM and SIGHUP terminate the process by default action.

# NETWORK

None.

# COMPATIBILITY

Platforms: run on Linux x86_64. A Windows x86_64 build was cross-compiled and run under Wine (see `docs/windows.md`); it has not been run on real Windows. It needs no GTK and no display, and links no C library.

Stability: **experimental.** Command names, options, text formats and exit statuses may change before a stable release; the author wants the syntax reviewed before it is frozen. The JSON schema is versioned (`schema_version` 1), but even version 1 may be revised while the program is pre-alpha. Exit statuses 0, 1, 2 and 3 are intended to remain.

# LIMITATIONS

No IPA, no reverse lookup from a glyph character, no sorting options, no multi-table operations, no writing of files (use shell redirection), no config options other than `dataset.path`, no completion scripts, and only these commands. Text-mode `list` output is not escaped. Reading from `-d -` (standard input as the table) is not supported.

# TROUBLESHOOTING

On Windows the console may not decode UTF-8 (`chcp 65001`) or draw private-use characters; see `docs/windows.md`. If the output shows boxes in place of glyphs, your terminal lacks the RE_iO Script font (`docs/user/getting-started.md`); the bytes are still correct (`reio-cli convert a111 | od -c`). If a run reads unexpected data, check for a `dataset.path` in the config file; `-d` overrides it. See also `docs/user/troubleshooting.md`.

# SEE ALSO

`reio-studio(1)`, `reio-studio-config(5)`, `reio-studio(7)`, `docs/user/command-line.md`, `docs/data/schema.md`

# AUTHOR

Project contributors.

# COPYRIGHT

Copyright (c) 2026 Dakota James Owen Keeler. SPDX-License-Identifier: GPL-2.0-or-later (name taken from the owner's other repositories; not separately confirmed).

# LICENSE

GPL-2.0-or-later (`LICENSE`); the core library it uses is LGPL-2.1-or-later WITH Simple-Library-Usage-exception; bundled data is MIT. See `reio-studio(1)`.

# AVAILABILITY

No public repository or issue tracker is configured yet; see `reio-studio(1)`.

# VERSION

This manual describes reio-cli 0.0.2 as of 2026-12-15.
