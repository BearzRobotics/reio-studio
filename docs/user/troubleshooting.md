# Troubleshooting and recovery

General rules: the program only reads datasets and config; it writes only files you choose, its dictionary store, and a font copy in the cache. When something fails, nothing was half-written (saves are atomic). Do not delete your files as a first step.

## Start-up

| You see | Cause | What to do |
|---|---|---|
| Window says "No dataset loaded. Cannot read PATH: …" | Wrong path or no permission (operand or `dataset.path`) | Check the path. The file is only read. Run `reio-studio` with no argument to use the bundled data |
| "… rejected (…): record N, field 'F': REASON" | The CSV is not valid; see `docs/data/schema.md` | Fix that record, or use the bundled data. Nothing was loaded; retry is safe |
| "Config PATH: BadToml: …" / "WrongType" | `config.toml` is malformed or a key has the wrong type | Fix the line named; the file is never rewritten |
| Program exits with a GTK message, no window | No display available | Start it inside a graphical session (`DISPLAY` or `WAYLAND_DISPLAY`) |
| `reio-studio: unknown argument` (status 2) | A mistyped option | `reio-studio --help` |

## Glyphs show as boxes

This also applies to the Characters tab (`characters.md`), which draws glyphs with the same private font copy.

RE_iO glyphs are private-use characters and need the RE_iO Script font. The program registers its bundled copy itself at each start, from `~/.cache/reio-studio/REiO-Script.ttf`. If the Explorer shows a font notice: check that directory is writable (a message on standard error says why the copy failed), or install the font yourself (`docs/user/getting-started.md`). Exported text and CSV contain the private-use characters; they display correctly only where the font is available.

## Transcription

| You see | Cause | What to do |
|---|---|---|
| "Not saved: …" | Destination not writable, disk full | Your work is still open and any old file is unchanged. Pick another place with Save As |
| "… is not a usable transcript project (…). Nothing was changed." | File is not a v1 project or is damaged | Open a backup copy. Format: `reio-transcript(5)` |
| "Opened. Warning: … different dataset revision" | The project was made with another glyph table | Check that glyphs still mean what you expect; nothing was altered |
| "Not exported: … cannot be drawn" (PDF) | A character is not in any usable font | Set `pdf.font` to a font that covers it (`reio-studio(1)`), or edit the named segment and track |
| Typing codes not inserted | Codes not in the loaded dataset | The status line lists them; they are kept as typed |

## Dictionary

| You see | Cause | What to do |
|---|---|---|
| "Not saved: an entry with this headword and language already exists." | Duplicate key | Change the headword or language, or edit the existing entry. Nothing was overwritten |
| "Pronunciation line N must look like …" | A pronunciation line lacks `ipa:`, `reio:` or `other:` | Fix that line |
| "… will not be overwritten, so changes are not stored" | The store file exists but is unreadable or invalid | Your changes stay in the window only. Use **Export…** now. Then inspect the file (`~/.local/share/reio-studio/dictionary.json`); fix or move it yourself, and restart |
| "Not stored: …" | Store directory not writable | Use **Export…** to keep the data |
| Import did nothing new | All entries were identical or conflicted and you chose Add new only | See the preview counts; choose Keep both or Replace deliberately |

## Backups

Copy your project files and `~/.local/share/reio-studio/dictionary.json` (or use Export). To restore, copy back or use Open / Import. Replacing a conflicting dictionary entry cannot be undone: export first.

## Still stuck

Include the exact message, the program version (`reio-studio --version`), and your desktop/GTK version when reporting. See `reio-studio(1)` AVAILABILITY.

## Audio

**"No microphone could be opened."** Nothing was recorded. Check that a microphone is connected and not muted, that the sound system is running (`pactl info` or `pw-cli info` on Linux), and that this program may use the microphone (a sandbox or, on Windows, *Settings > Privacy > Microphone* can block it). Then press Record again.

**"No sound output could be opened."** Same checks for the speakers or headphones; some systems allow only one program on a device.

**Recording is off.** The Audio tab says why: the recordings folder could not be created, or its `library.json` is unreadable. An unreadable manifest is never overwritten; fix or move the file, or point `audio.recordings_dir` at another folder, then restart.

**"The file no longer matches the checksum…"** The WAV was changed after it was added (edited, replaced, damaged). It is not played. Delete the clip and add the original again.

**"That file is not a 16-bit PCM WAV file…"** Only plain 16-bit PCM WAV is read. Convert other formats first (for example `ffmpeg -i in.mp3 -ac 1 out.wav`).

**Playback seems silent.** Check the system volume and output device. To rule out the program, set `REIO_STUDIO_AUDIO=null`: if the tab then behaves the same but silent, the program is working and the sound system is the problem.
