# Characters (character map)

Purpose: look up RE_iO glyphs in the font and copy them into any program. The **Characters** tab works like the character map of an operating system, for the RE_iO Script font only: a scrolling grid with every glyph of the loaded dataset, a search box, and buttons that copy a glyph, its code point or its typing code.

Prerequisites: a loaded dataset (the bundled one by default). The program draws the glyphs itself with its own private copy of the font; you do not have to install anything to use this tab (see "Pasting into other programs" for when you do).

Terms: a **glyph** is the drawn shape; a **code point** (written `U+E000`) is the number the font assigns to it; a **typing code** (for example `a111`) is the short code in the dataset that identifies a sound. RE_iO glyphs live in the Unicode private use area, so they mean nothing to a program that does not have the font.

## Steps

1. Open the **Characters** tab. The grid shows every glyph, with "Showing 2268 of 2268 glyphs" above it (the numbers are for the bundled dataset).
2. To narrow the grid, type in the search box. It finds text in the place, manner and voicing, in the typing code, and in the code point written `U+E01` or `e01` (the same search as the Explorer; at most 256 bytes are used). The count above the grid updates; "No glyph matches this search." appears when nothing fits. Clearing the box shows everything again.
3. Select a glyph (click, or move with the arrow keys). Its large drawing, code point, typing code, place, manner and voicing appear under the grid. The voicing is upstream's label, which the designer has not confirmed. Hovering a glyph shows its code point and typing code.
4. Copy it:
   - **Copy character** puts the glyph itself on the clipboard.
   - **Copy code point** puts text such as `U+E004` on the clipboard.
   - **Copy typing code** puts text such as `a511` on the clipboard.
5. To gather several glyphs, double-click each one (or select it and press **Enter**, or press **Add to Copy box**). They appear in the **Copy box** in the order you add them. You can also type and edit in the box. **Copy all** copies the box's whole text; **Clear** empties it. The line at the bottom says what was copied, for example "Copied the character."

Selecting a glyph here also selects it for **Insert selected sound** in the Transcription tab and for the Explorer's copy buttons.

## Pasting into other programs

The clipboard holds the private-use character. A program shows the glyph only if it can use the RE_iO Script font; otherwise it shows an empty box or a placeholder, although the character is intact and will display once the font is available. To use the font in other programs:

- **Windows:** the Windows download contains the font in its `fonts` folder. Right-click `REiO-Script.ttf` and choose **Install** (or **Install for all users**).
- **Linux:** copy the font to `~/.local/share/fonts/` and run `fc-cache -f`, then restart the other program. The program's own disposable copy is `~/.cache/reio-studio/REiO-Script.ttf`; the authorized original is in the repository under `data/reio-script/`.

The program never installs fonts for you or changes system fonts. The font is MIT-licensed (`data/reio-script/LICENSE`), so you may install it.

## Limits and good to know

- Every glyph shown comes from the dataset's table. A code point in the font that the table does not list does not appear here.
- Nothing about pronunciation is shown or inferred, and no IPA is offered: no reviewed mapping exists (`docs/data/mapping-limitations.md`).
- Searching for the glyph itself (pasting it into the search box) finds nothing; search by code point or typing code.
- The Copy box is not saved. It is empty each time the program starts.
- If the grid shows empty boxes or letters instead of RE_iO shapes, the private font copy could not be registered; see `troubleshooting.md` ("Glyphs are not drawn").

## Verification status

Checked on a private X11 display (Linux, 2026-12-15): the tab lists 2268 glyphs; searching `U+E01` leaves 16; double-clicking two glyphs fills the Copy box; **Copy all** puts exactly those two characters on the clipboard (pasting them back reproduced them). The Windows build (`reio-studio.exe`, under Wine, same day) drew the real glyphs in the grid. On real Windows 11 (a virtual machine) the grid drew the real glyphs, selecting showed the details and **Copy character** reported success. Not checked: pasting into other programs on Windows, keyboard-only use of the grid, screen readers, Wayland.
