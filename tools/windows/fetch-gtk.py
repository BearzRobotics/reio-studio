#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Fetch the GTK 4 runtime for the Windows build from MSYS2's UCRT64 repository.

Two modes:
  fetch-gtk.py resolve OUTDIR   Resolve gtk4 and its runtime dependencies from the CURRENT repository
                                database, write gtk-packages.lock (file name + SHA-256 + size) and
                                download them into OUTDIR/pkgs.
  fetch-gtk.py fetch   OUTDIR   Download exactly the files in gtk-packages.lock (SHA-256 checked) and
                                unpack them into OUTDIR/sysroot. Reproducible while MSYS2 still hosts
                                the files; if one is gone, run `resolve` again and commit the new lock.

Only the Python standard library and the `zstd` and `tar` commands are used. Downloads go to the
public MSYS2 mirror over HTTPS; nothing about the user or the project is sent. The database file is
NOT signature-checked here (MSYS2 signs with PGP); the per-file hashes protect against corruption
and against a changed file under an already-locked name, not against a compromised mirror at the
time `resolve` is run. Review the lock file in a pull request like any other change.
"""
import hashlib, os, re, subprocess, sys, tarfile, urllib.request

REPO = "https://mirror.msys2.org/mingw/ucrt64/"
PREFIX = "mingw-w64-ucrt-x86_64-"
ROOTS = ["gtk4", "adwaita-icon-theme", "gdk-pixbuf2", "shared-mime-info"]
# Pieces this program never uses: compilers, docs, build tools. (GStreamer stays: libgtk-4 imports it directly.) (The Vulkan loader stays: gtk4.pc
# requires it, and GTK can fall back to Vulkan rendering.)
SKIP = re.compile(r"^(cc$|gcc|gtk-update-icon-cache|python|libsoup|"
                  r"gtk-doc|gi-docgen|gobject-introspection|meson|cmake|pkgconf|shaderc|sassc)")
HERE = os.path.dirname(os.path.abspath(__file__))
LOCK = os.path.join(HERE, "gtk-packages.lock")


def sh(*args, **kw):
    return subprocess.run(args, check=True, **kw)


def load_db(work):
    path = os.path.join(work, "ucrt64.db")
    urllib.request.urlretrieve(REPO + "ucrt64.db", path)
    out = os.path.join(work, "db")
    os.makedirs(out, exist_ok=True)
    p = subprocess.run(["zstd", "-dc", path], check=True, capture_output=True)
    with tarfile.open(fileobj=__import__("io").BytesIO(p.stdout)) as t:
        t.extractall(out, filter="data")
    pk, prov = {}, {}
    for d in os.listdir(out):
        desc = open(os.path.join(out, d, "desc"), encoding="utf-8").read()
        f = {}
        for m in re.finditer(r"%(\w+)%\n(.*?)\n\n", desc + "\n", re.S):
            f[m.group(1)] = m.group(2).split("\n")
        name = f["NAME"][0]
        pk[name] = {"file": f["FILENAME"][0], "sha": f["SHA256SUM"][0], "size": int(f["CSIZE"][0]),
                    "deps": [re.split(r"[<>=]", x)[0] for x in f.get("DEPENDS", [])]}
        for pv in f.get("PROVIDES", []):
            prov[re.split(r"[<>=]", pv)[0]] = name
    return pk, prov


def closure(pk, prov):
    seen, todo = {}, [PREFIX + r for r in ROOTS]
    while todo:
        n = todo.pop()
        n = n if n in pk else prov.get(n, n)
        if n in seen or n not in pk:
            if n not in pk and n not in seen:
                sys.stderr.write("note: dependency %s not in repository, skipped\n" % n)
            continue
        short = n[len(PREFIX):] if n.startswith(PREFIX) else n
        if SKIP.match(short):
            continue
        seen[n] = pk[n]
        todo += pk[n]["deps"]
    return seen


def download(entry, dest):
    path = os.path.join(dest, entry["file"])
    if not os.path.exists(path):
        urllib.request.urlretrieve(REPO + entry["file"], path)
    h = hashlib.sha256(open(path, "rb").read()).hexdigest()
    if h != entry["sha"]:
        os.remove(path)
        sys.exit("checksum mismatch for %s: got %s, expected %s" % (entry["file"], h, entry["sha"]))


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ("resolve", "fetch"):
        sys.exit(__doc__)
    mode, out = sys.argv[1], os.path.abspath(sys.argv[2])
    pkgs = os.path.join(out, "pkgs")
    os.makedirs(pkgs, exist_ok=True)
    if mode == "resolve":
        pk, prov = load_db(out)
        want = closure(pk, prov)
        with open(LOCK, "w") as fh:
            fh.write("# MSYS2 UCRT64 packages for the Windows GTK 4 runtime. Written by fetch-gtk.py resolve.\n")
            fh.write("# sha256  size  file\n")
            for n in sorted(want):
                e = want[n]
                fh.write("%s %d %s\n" % (e["sha"], e["size"], e["file"]))
        entries = list(want.values())
    else:
        entries = []
        for line in open(LOCK):
            if line.startswith("#") or not line.strip():
                continue
            sha, size, f = line.split()
            entries.append({"sha": sha, "size": int(size), "file": f})
    for e in entries:
        download(e, pkgs)
    root = os.path.join(out, "sysroot")
    os.makedirs(root, exist_ok=True)
    for e in entries:
        p = subprocess.Popen(["zstd", "-dc", os.path.join(pkgs, e["file"])], stdout=subprocess.PIPE)
        with tarfile.open(fileobj=p.stdout, mode="r|") as t:
            t.extractall(root, filter="data")
        p.wait()
    # Zig looks for NAME.lib / libNAME.a but not MinGW's libNAME.dll.a import libraries. The file
    # format is the same, so give each import library a NAME.lib alias (never replacing a real file).
    libdir = os.path.join(root, "ucrt64", "lib")
    for f in sorted(os.listdir(libdir)):
        if f.startswith("lib") and f.endswith(".dll.a"):
            alias = os.path.join(libdir, f[3:-6] + ".lib")
            if not os.path.lexists(alias):
                os.symlink(f, alias)
    # Every MSYS2 package unpacks under ucrt64/ ; give callers a stable path.
    print("packages: %d, sysroot: %s" % (len(entries), os.path.join(root, "ucrt64")))


main()
