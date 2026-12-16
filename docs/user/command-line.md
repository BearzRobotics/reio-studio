# Command line (reio-cli)

Purpose: get at the same glyph table from a terminal or a script, without opening the window. The syntax is experimental; the full reference is `reio-cli(1)`.

Prerequisite: `zig build` has produced `zig-out/bin/reio-cli`. No display is needed.

## Quick tour

Each command below was run on 2026-12-15 against the bundled table; outputs are abbreviated.

1. **Check the table.** `reio-cli validate` prints `OK: bundled`, `sounds: 2268` and `attested (upstream assertion): 566`, plus the checksum. Use `-d my.csv` for your own table. A bad table gives status 1 and a message naming the record and field.
2. **List sounds.** `reio-cli list --manner Stop --voicing voiced` prints one tab-separated line per sound. Add `--json` for a script-friendly form. No match prints nothing and succeeds.
3. **Show one sound.** `reio-cli show a111` or `reio-cli show U+E000` prints every field. A code that is not in the table exits with status 1.
4. **Type glyphs.** `reio-cli convert a111 b111` prints the two private-use characters. Unknown codes stay as typed and make the status 3, so a script can tell the result is partial.

## Reading the result

- Glyphs are private-use characters: a terminal without the RE_iO Script font shows boxes, but the characters are correct. Install the font as in `getting-started.md`.
- `voicing` is upstream's unconfirmed label and "attested" is upstream's assertion, exactly as in the window.
- Text output of `list` is not escaped. In scripts, use `--json` and a JSON parser.

## Exit statuses

0 success · 1 invalid table, config, input or not found · 2 usage error · 3 partial (`convert`). Example:

    reio-cli convert a111 zzz > out.txt || echo "status $?"

prints `status 3` and still writes the converted text to `out.txt`; the unknown token is named on standard error.

## Common mistakes

| You did | Result | Fix |
|---|---|---|
| `reio-cli show e000` | no sound found | Write `U+E000`; bare hex is not accepted |
| `reio-cli list --place bilabial` | no output | `--place` is exact and case sensitive (`Bilabial`); use `--search` for a loose match |
| `reio-cli list file.csv` | usage error | Use `-d file.csv` |
| Config file has a typo | status 1, message | Fix it, or pass `-d` |

See also `troubleshooting.md` and `docs/data/schema.md`.
