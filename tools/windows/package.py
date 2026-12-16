#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Assemble the Windows distribution folder.

  package.py SYSROOT/ucrt64 BUILD_BIN DESTDIR [--query-loaders "wine64 {exe}"]

SYSROOT/ucrt64  the unpacked MSYS2 UCRT64 runtime (see fetch-gtk.py)
BUILD_BIN       folder holding reio-studio.exe and reio-cli.exe (zig build output)
DESTDIR         folder to create (must not exist)

Copies the two programs, exactly the DLLs they import (found by reading PE import tables, so
nothing unused ships), the GSettings schemas (compiled with the host's glib-compile-schemas),
the Adwaita icon theme, the gdk-pixbuf loaders with a loaders.cache using relative paths, and
the licence texts of every bundled package. Python standard library only.
"""
import os, re, shutil, struct, subprocess, sys

SYSTEM_DLLS = {  # provided by Windows itself; never bundled (lower case)
    "kernel32.dll", "user32.dll", "gdi32.dll", "advapi32.dll", "shell32.dll", "ole32.dll", "oleaut32.dll",
    "msvcrt.dll", "ws2_32.dll", "comdlg32.dll", "comctl32.dll", "imm32.dll", "winmm.dll", "version.dll",
    "shlwapi.dll", "usp10.dll", "dwmapi.dll", "uxtheme.dll", "setupapi.dll", "bcrypt.dll", "crypt32.dll",
    "dnsapi.dll", "iphlpapi.dll", "mpr.dll", "netapi32.dll", "userenv.dll", "winspool.drv", "opengl32.dll",
    "d3d11.dll", "dxgi.dll", "dwrite.dll", "d2d1.dll", "ntdll.dll", "rpcrt4.dll", "secur32.dll", "wldap32.dll",
    "dbghelp.dll", "psapi.dll", "propsys.dll", "shcore.dll", "windowscodecs.dll", "msimg32.dll", "cfgmgr32.dll",
    "gdiplus.dll", "dcomp.dll", "d3d12.dll", "d3d9.dll", "d3dcompiler_47.dll", "mfplat.dll", "mf.dll", "mfreadwrite.dll", "mfuuid.dll", "strmiids.dll", "dsound.dll", "dinput8.dll", "xinput1_4.dll", "wsock32.dll", "msacm32.dll", "avrt.dll", "shlwapi.dll", "hid.dll", "wintrust.dll", "ncrypt.dll", "api-ms-win-crt-*", "ucrtbase.dll", "vulkan-1.dll.system",
}


def imports(path):
    """Names of the DLLs imported by a PE32+ file (static imports only)."""
    b = open(path, "rb").read()
    pe = struct.unpack_from("<I", b, 0x3C)[0]
    if b[pe:pe + 4] != b"PE\0\0":
        raise ValueError(path + ": not a PE file")
    nsec = struct.unpack_from("<H", b, pe + 6)[0]
    optsz = struct.unpack_from("<H", b, pe + 20)[0]
    opt = pe + 24
    if struct.unpack_from("<H", b, opt)[0] != 0x20B:
        raise ValueError(path + ": not PE32+")
    imp_rva = struct.unpack_from("<I", b, opt + 112 + 8)[0]
    secs = []
    for i in range(nsec):
        o = opt + optsz + 40 * i
        vsize, va, rsize, raw = struct.unpack_from("<IIII", b, o + 8)
        secs.append((va, max(vsize, rsize), raw))

    def off(rva):
        for va, sz, raw in secs:
            if va <= rva < va + sz:
                return rva - va + raw
        raise ValueError("bad rva in " + path)

    out = []
    if imp_rva:
        o = off(imp_rva)
        while True:
            name_rva = struct.unpack_from("<I", b, o + 12)[0]
            if name_rva == 0:
                break
            n = off(name_rva)
            out.append(b[n:b.index(b"\0", n)].decode("ascii"))
            o += 20
    return out


def is_system(name):
    n = name.lower()
    return n in SYSTEM_DLLS or n.startswith("api-ms-win-")


def closure(roots, bindir):
    have = {os.path.basename(r): r for r in roots}
    todo, found = list(roots), {}
    local = {f.lower(): f for f in os.listdir(bindir)}
    while todo:
        cur = todo.pop()
        for dll in imports(cur):
            if is_system(dll) or dll.lower() in (k.lower() for k in found) or dll in have:
                continue
            real = local.get(dll.lower())
            if real is None:
                sys.stderr.write("warning: %s imports %s, which is neither a Windows system DLL nor in the runtime\n" % (os.path.basename(cur), dll))
                continue
            found[real] = os.path.join(bindir, real)
            todo.append(found[real])
    return found


def main():
    args = sys.argv[1:]
    query = None
    if "--query-loaders" in args:
        i = args.index("--query-loaders")
        query = args[i + 1]
        del args[i:i + 2]
    if len(args) != 3:
        sys.exit(__doc__)
    rt, build, dest = [os.path.abspath(a) for a in args]
    if os.path.exists(dest):
        sys.exit("refusing to overwrite " + dest)
    os.makedirs(dest)
    exes = [os.path.join(build, n) for n in ("reio-studio.exe", "reio-cli.exe")]
    for e in exes:
        shutil.copy2(e, dest)
    dlls = closure(exes, os.path.join(rt, "bin"))
    # Loaders and the SVG icon path pull in more DLLs than the exe itself: walk those too.
    loaders = os.path.join(rt, "lib", "gdk-pixbuf-2.0", "2.10.0", "loaders")
    keep = ["png", "svg", "ico", "bmp", "gif", "jpeg", "webp"]
    ldlls = [os.path.join(loaders, "libpixbufloader-%s.dll" % k) for k in keep if os.path.exists(os.path.join(loaders, "libpixbufloader-%s.dll" % k))]
    dlls.update(closure(ldlls, os.path.join(rt, "bin")))
    for name, src in sorted(dlls.items()):
        shutil.copy2(src, dest)
    # GSettings schemas
    sd = os.path.join(dest, "share", "glib-2.0", "schemas")
    os.makedirs(sd)
    for f in os.listdir(os.path.join(rt, "share", "glib-2.0", "schemas")):
        if f.endswith(".gschema.xml") and f.startswith("org.gtk.gtk4"):
            shutil.copy2(os.path.join(rt, "share", "glib-2.0", "schemas", f), sd)
    subprocess.run(["glib-compile-schemas", sd], check=True)
    # Icons: Adwaita (symbolic icons are what GTK 4 widgets use) plus hicolor's index.
    shutil.copytree(os.path.join(rt, "share", "icons", "Adwaita"), os.path.join(dest, "share", "icons", "Adwaita"),
                    ignore=shutil.ignore_patterns("cursors"))
    shutil.copytree(os.path.join(rt, "share", "icons", "hicolor"), os.path.join(dest, "share", "icons", "hicolor"))
    # Pixbuf loaders + a cache with paths relative to the install folder.
    ld = os.path.join(dest, "lib", "gdk-pixbuf-2.0", "2.10.0", "loaders")
    os.makedirs(ld)
    for l in ldlls:
        shutil.copy2(l, ld)
    if query:
        cmd = query.replace("{exe}", os.path.join(rt, "bin", "gdk-pixbuf-query-loaders.exe")).split()
        env = dict(os.environ, GDK_PIXBUF_MODULEDIR=ld)
        txt = subprocess.run(cmd + [os.path.join(ld, os.path.basename(l)) for l in ldlls], check=True, capture_output=True, text=True, env=env).stdout
        def rel(m):
            p = m.group(1).replace("\\\\", "/")
            return '"lib\\\\gdk-pixbuf-2.0\\\\2.10.0\\\\loaders\\\\%s"' % p.rsplit("/", 1)[-1]
        txt = re.sub(r'^"([^"\n]*\.dll)"$', rel, txt, flags=re.M)
        open(os.path.join(dest, "lib", "gdk-pixbuf-2.0", "2.10.0", "loaders.cache"), "w", newline="\n").write(txt)
    # fontconfig configuration (the program points FONTCONFIG_PATH here; see registerBundledFont)
    shutil.copytree(os.path.join(rt, "etc", "fonts"), os.path.join(dest, "etc", "fonts"))
    # Licence texts of the bundled runtime
    lic = os.path.join(dest, "licenses", "runtime")
    shutil.copytree(os.path.join(rt, "share", "licenses"), lic)
    # Fonts (MIT) for installing system-wide by hand, documents, licences, offline help.
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    fd = os.path.join(dest, "fonts")
    os.makedirs(fd)
    for f in ("REiO-Script.ttf", "REiO-Script-Attested.ttf", "LICENSE", "PROVENANCE.md"):
        shutil.copy2(os.path.join(repo, "data", "reio-script", f), fd)
    for f in ("LICENSE", "LICENSE.LGPL", "NOTICE", "README.md"):
        shutil.copy2(os.path.join(repo, f), dest)
    shutil.copy2(os.path.join(repo, "tools", "windows", "README-WINDOWS.txt"), dest)
    shutil.copytree(os.path.join(repo, "docs"), os.path.join(dest, "docs"))
    # Translation catalogs: the program also looks in <program folder>\\locale (src/app/i18n.zig).
    shutil.copytree(os.path.join(repo, "data", "locale"), os.path.join(dest, "locale"))
    shutil.copy2(os.path.join(repo, "tools", "windows", "gtk-packages.lock"), os.path.join(dest, "licenses", "gtk-packages.lock"))
    print("bundled %d DLLs, %d loaders" % (len(dlls), len(ldlls)))


main()
