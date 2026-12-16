#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Convert one manual page from docs/manpages/*.md to roff (man(7)), for the OPTIONAL roff install.

    md2man.py SOURCE.N.md OUT.N [VERSION]

The Markdown pages are the master copies (DKDE's dkman reads them directly); roff pages exist for
systems whose man(1) cannot read Markdown. `zig build -Dman-roff=true` runs this script; nothing
else needs Python. It supports exactly the constructs the pages use: `#`/`##` headings, paragraphs,
four-space indented blocks and fenced blocks (kept literally), `term` + `: text` definition lists,
pipe tables, `-` bullets, `inline code` and **bold**. Anything else is passed through as text.
"""
import re
import sys
from pathlib import Path


def esc(text):
    """Escape text for roff: backslash, hyphen-minus (so options can be copied), leading dots."""
    return text.replace("\\", "\\e").replace("-", "\\-")


def inline(text):
    """`code` and **bold** become bold; the rest is plain. Code is never re-interpreted."""
    out = []
    pos = 0
    for m in re.finditer(r"`([^`]+)`|\*\*([^*]+)\*\*", text):
        out.append(esc(text[pos:m.start()]))
        out.append("\\fB" + esc(m.group(1) or m.group(2)) + "\\fP")
        pos = m.end()
    out.append(esc(text[pos:]))
    return "".join(out)


def line_safe(s):
    return "\\&" + s if s[:1] in ".'" else s


def cells(row):
    parts = re.split(r"(?<!\\)\|", row.strip())
    return [c.strip().replace("\\|", "|") for c in parts[1:-1]]


def table(rows):
    head = cells(rows[0])
    body = [cells(r) for r in rows[2:]]
    n = len(head)
    # Column widths follow the longest cell, within the 6.5 inch of a text column.
    longest = [max(len(r[i]) if i < len(r) else 0 for r in [head] + body) for i in range(n)]
    weights = [max(10, min(l, 60)) for l in longest]
    widths = ["w(%.2fi)" % max(1.0, 5.7 * w / sum(weights)) for w in weights]
    out = [".TS", "allbox;", " ".join("lb" + w for w in widths), " ".join("l" + w for w in widths) + "."]
    for r in [head] + body:
        r = r + [""] * (n - len(r))
        out.append("\n".join(["T{", "\nT}\tT{\n".join(line_safe(inline(c)) for c in r), "T}"]))
    out.append(".TE")
    return out


def convert(md, name, section, version, date):
    lines = md.split("\n")
    out = ['.TH "%s" %s "%s" "%s" "RE_iO Studio"' % (name.upper(), section, date, version)]
    i = 0
    in_name = False
    while i < len(lines):
        line = lines[i]
        if not line.strip():
            i += 1
            continue
        m = re.match(r"(#{1,2}) (.*)$", line)
        if m:
            out.append((".SH " if len(m.group(1)) == 1 else ".SS ") + '"%s"' % esc(m.group(2)).upper().replace('"', "") if len(m.group(1)) == 1
                       else '.SS "%s"' % esc(m.group(2)).replace('"', ""))
            in_name = len(m.group(1)) == 1 and m.group(2).strip().upper() == "NAME"
            i += 1
            continue
        if line.startswith("```"):
            i += 1
            block = []
            while i < len(lines) and not lines[i].startswith("```"):
                block.append(lines[i])
                i += 1
            i += 1
            out += [".PP", ".RS 3", ".nf"] + [line_safe(esc(b)) for b in block] + [".fi", ".RE"]
            continue
        if line.startswith("    "):
            block = []
            while i < len(lines) and (lines[i].startswith("    ") or (not lines[i].strip() and i + 1 < len(lines) and lines[i + 1].startswith("    "))):
                block.append(lines[i][4:])
                i += 1
            out += [".PP", ".RS 3", ".nf"] + [line_safe(esc(b)) for b in block] + [".fi", ".RE"]
            continue
        if line.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].startswith("|"):
                rows.append(lines[i])
                i += 1
            out += table(rows)
            continue
        if line.startswith("- "):
            while i < len(lines) and lines[i].startswith("- "):
                out += [".IP \\(bu 2", line_safe(inline(lines[i][2:]))]
                i += 1
            continue
        if i + 1 < len(lines) and lines[i + 1].startswith(": "):
            out += [".TP", "\\fB%s\\fP" % esc(line.strip().strip("`"))] if "\\fB" not in line else [".TP", inline(line.strip())]
            i += 1
            first = True
            while i < len(lines) and lines[i].strip() and (lines[i].startswith(": ") or not first):
                text = lines[i][2:] if lines[i].startswith(": ") else lines[i].strip()
                if not first:
                    out.append(".IP")
                out.append(line_safe(inline(text)))
                first = False
                i += 1
            continue
        # a paragraph: consecutive plain lines
        para = []
        while i < len(lines) and lines[i].strip() and not re.match(r"(#{1,2} |\|)|    |```|- ", lines[i]) and not (i + 1 < len(lines) and lines[i + 1].startswith(": ")):
            para.append(lines[i].strip())
            i += 1
        if not para:  # a line that starts like markup but matched nothing: keep it as text
            para = [lines[i].strip()]
            i += 1
        text = " ".join(para)
        if in_name:
            left, _, right = text.partition(" - ")
            out += [".PP", line_safe(inline(left) + " \\- " + inline(right))]
            in_name = False
        else:
            out += [".PP"] + [line_safe(inline(text))]
    return "\n".join(out) + "\n"


def main(argv):
    if len(argv) not in (2, 3):
        sys.exit(__doc__)
    src, dst = Path(argv[0]), Path(argv[1])
    version = argv[2] if len(argv) == 3 else ""
    m = re.match(r"(.+)\.(\d)\.md$", src.name)
    if not m:
        sys.exit("source must be named NAME.SECTION.md")
    from datetime import date
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(convert(src.read_text(encoding="utf-8"), m.group(1), m.group(2), version, date.today().isoformat()), encoding="utf-8")


main(sys.argv[1:])
