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
zig build -Doptimize=ReleaseSafe --prefix "$out/prefix-$$"
mkdir -p "$stage/bin" "$stage/fonts"
cp "$out/prefix-$$/bin/reio-studio" "$out/prefix-$$/bin/reio-cli" "$stage/bin/"
cp data/reio-script/REiO-Script.ttf data/reio-script/REiO-Script-Attested.ttf data/reio-script/LICENSE \
   data/reio-script/PROVENANCE.md "$stage/fonts/"
cp LICENSE LICENSE.LGPL NOTICE README.md "$stage/"
cp -r docs "$stage/docs"
rm -rf "$out/prefix-$$"
tar -C "$out" -czf "$out/$name.tar.gz" "$name"
echo "$out/$name.tar.gz"
