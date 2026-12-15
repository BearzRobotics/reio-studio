# Transcription workspace

Purpose: write one passage as parallel tracks, aligned segment by segment: your ordinary **Text**, your **IPA**, the **RE_iO** glyphs, and a **Note**. The program does not convert between tracks; every track is what you type.

Open the **Transcription** tab. Each numbered row is one segment.

## Steps

1. **Add segment** inserts an empty row after the current one (the row whose cell you last clicked).
2. Type in any cell. Consecutive typing in one cell is one undo step.
3. To put glyphs in the RE_iO cell:
   - select a sound in the **Explorer** tab, return, and press **Insert selected sound** (inserts at the cursor of the current RE_iO cell), or
   - type typing codes (for example `a111 b111`) in the codes box and press **Insert codes**. Codes are looked up in the loaded dataset. Anything that is not a typing code in it stays as typed, and the status line lists it.
4. **Find next** selects the next cell, in any track, containing the text (ASCII case ignored); it wraps to the start.
5. **Undo** / **Redo** step back and forward (up to 200 steps). **Delete segment** is undoable too.
6. **Save**, **Save As…**, **Open…**, **New**. The window title shows `*` when there are unsaved changes. **New**, **Open…** and closing the window ask before discarding unsaved changes; choose Cancel, then Save, to keep them.
7. **Export text…**, **Export CSV…** and **Export PDF…** write plain text, CSV or a PDF (see `reio-transcript(5)`).

## Good to know

- Saves are atomic: a failed save leaves the old file as it was, and your open work stays open.
- Files store glyphs as private-use characters. Other programs show them only if the RE_iO Script font is installed.
- If you open a project made with a different dataset revision, a warning says so.
- Not yet: keyboard shortcuts for undo/redo and the buttons (use the buttons; text fields have GTK's own Ctrl+Z for the text you are typing), side-by-side alignment of tokens within a cell, drag-to-reorder, splitting or merging segments, PDF export.

## PDF export

A4 pages, one block per segment with a labelled line for each non-empty track, wrapped to the page width (tabs print as spaces). The RE_iO track is drawn with the RE_iO Script font, **embedded** in the PDF (only the glyphs used), so it looks right on any machine. Text, IPA and Note use the built-in Helvetica when every character is Western European (WinAnsi).

For anything else, such as IPA symbols, set a TrueType font in `~/.config/reio-studio/config.toml`:

    [pdf]
    font = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

The font is embedded too (only glyphs used) and a font that forbids embedding is refused. If a cell has a character no available font can draw, the export stops, tells you the segment, track and character, and writes nothing; it never substitutes or drops text. Not supported: right-to-left and shaped scripts (Arabic, Indic), custom page size or fonts per track.

## Keyboard and common errors

Tab moves between the four cells of a row and the toolbar buttons; Enter in the codes box does not press **Insert codes** (use the button). There is no Ctrl+Z, Ctrl+S or Ctrl+O. Common errors and fixes are in `troubleshooting.md`; the file format is `reio-transcript(5)`.

Warnings before destructive actions: **New**, **Open…** and closing ask "Discard unsaved changes?" with Cancel as the default. Deleting a segment is undoable. There is no confirmation when exporting over an existing file chosen in the dialog beyond the GTK dialog's own prompt (not tested).
