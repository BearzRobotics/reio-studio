#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Draw the program icon from one glyph of the bundled RE_iO Script font.

    make-icon.py CODEPOINT OUT.svg      e.g. make-icon.py E000 data/icons/reio-studio.svg

The glyph outline is read from data/reio-script/REiO-Script.ttf (MIT, the designer's work) and
drawn white on a dark rounded square. Needs fontTools (`pip install fonttools`).
"""
import sys
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.transformPen import TransformPen

FONT = Path(__file__).resolve().parents[2] / "data" / "reio-script" / "REiO-Script.ttf"
SIZE = 256
BOX = 150          # the glyph is fitted into a BOX x BOX square, centred
BACKGROUND = "#1f3a5f"
INK = "#f4f1ea"

def main(argv):
    if len(argv) != 2:
        sys.exit(__doc__)
    cp = int(argv[0], 16)
    out = Path(argv[1])
    font = TTFont(str(FONT))
    name = font.getBestCmap().get(cp)
    if name is None:
        sys.exit("U+%04X is not in the font" % cp)
    gs = font.getGlyphSet()
    bp = BoundsPen(gs)
    gs[name].draw(bp)
    x0, y0, x1, y1 = bp.bounds
    scale = BOX / max(x1 - x0, y1 - y0)
    # font units (y up) -> icon pixels (y down), centred
    dx = (SIZE - (x1 - x0) * scale) / 2 - x0 * scale
    dy = (SIZE + (y1 - y0) * scale) / 2 + y0 * scale
    pen = SVGPathPen(gs, ntos=lambda v: ("%.2f" % v).rstrip("0").rstrip("."))
    gs[name].draw(TransformPen(pen, (scale, 0, 0, -scale, dx, dy)))
    out.write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">\n'
        '  <title>RE_iO Studio</title>\n'
        '  <rect width="%d" height="%d" rx="48" fill="%s"/>\n'
        '  <path d="%s" fill="%s"/>\n'
        '</svg>\n' % (SIZE, SIZE, SIZE, SIZE, SIZE, SIZE, BACKGROUND, pen.getCommands(), INK),
        encoding="utf-8")
    print("U+%04X (%s) -> %s" % (cp, name, out))

main(sys.argv[1:])
