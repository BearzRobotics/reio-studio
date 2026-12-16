#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Assemble the Linux tarball: tools/linux/package.sh OUTDIR
# Builds ReleaseSafe executables for the host, then packs them with the documentation, fonts and
# licences. The programs link the system GTK 4, so GTK 4 (4.10 or newer, see docs/build.md) must be
# installed where the tarball is unpacked. Writes OUTDIR/reio-studio-VERSION-linux-ARCH.tar.gz.
set -eu
out=${1:?usage: package.sh OUTDIR}
cd "$(dirname "$0")/../.."
version=$(sed -n 's/^    \.version = "\(.*\)",/\1/p' build.zig.zon)
arch=$(uname -m)
name=reio-studio-$version-linux-$arch
stage=$out/$name
[ ! -e "$stage" ] || { echo "refusing to overwrite $stage" >&2; exit 1; }
# The tarball is an install tree: copy it over a prefix (cp -r NAME/* /usr/local/ or ~/.local/).
zig build -Doptimize=ReleaseSafe --prefix "$stage"
mkdir -p "$stage/fonts"
cp data/reio-script/REiO-Script.ttf data/reio-script/REiO-Script-Attested.ttf data/reio-script/LICENSE \
   data/reio-script/PROVENANCE.md "$stage/fonts/"
cp LICENSE LICENSE.LGPL NOTICE README.md "$stage/"
cat > "$stage/README-LINUX.txt" <<'EOT'
RE_iO Studio, Linux x86-64. Needs GTK 4 (4.10 or newer) installed.

Run in place:   bin/reio-studio     (and bin/reio-cli)
Install:        cp -r bin share /usr/local/      or      cp -r bin share ~/.local/

share/ holds the desktop entry, icons, AppStream metadata, the documentation
(share/doc/reio-studio, plain text) and the manuals as Markdown
(share/reio-studio/help). For man(1) pages or dkman, see docs/build.md,
"Installation" (build options man-roff and man-markdown). fonts/ holds the
RE_iO Script font (MIT) to install by hand if you want the glyphs in other
programs. Uninstall: delete the files you copied; your data is never in them.
EOT
tar -C "$out" -czf "$out/$name.tar.gz" "$name"
echo "$out/$name.tar.gz"
