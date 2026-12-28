#!/bin/bash
# Builds Bloodsnap and writes a .deb and a .tar.gz to dist/.
set -euo pipefail
umask 022
cd "$(dirname "$0")/../.."
version=$(sed -n 's/.*NUMBER: str = "\(.*\)"/\1/p' src/version.blood)
[ -n "$version" ]
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
mkdir -p dist

exe="$work/bloodsnap"
cli="$work/bsnap"
# Packed relocations would need glibc 2.36, and Ubuntu 22.04 has 2.35. Blood's default processor is x86-64-v3, which has AVX.
export BLOOD_CPU=x86-64 BLOOD_NO_RELR=1
blood build bloodsnap.main --release --opt z --lto full -o "$exe"
blood build bsnap.main --release --opt z --lto full -o "$cli"
for program in "$exe" "$cli"; do [ "$(objdump -d "$program" | grep -c '%ymm')" = 0 ]; done

deb="$work/deb"
install -Dm755 "$exe" "$deb/usr/bin/bloodsnap"
install -Dm755 "$cli" "$deb/usr/bin/bsnap"
install -Dm644 tools/linux/io.github.navinor.bloodsnap.desktop -t "$deb/usr/share/applications"
install -Dm644 assets/bloodsnap.svg "$deb/usr/share/icons/hicolor/scalable/apps/bloodsnap.svg"
install -Dm644 LICENSE "$deb/usr/share/doc/bloodsnap/copyright"
mkdir -p "$deb/DEBIAN"
cat >"$deb/DEBIAN/control" <<EOF
Package: bloodsnap
Version: $version
Architecture: amd64
Maintainer: navinor <50366676+navinor@users.noreply.github.com>
Section: graphics
Priority: optional
Homepage: https://github.com/navinor/bloodsnap
Installed-Size: $(du -sk "$deb/usr" | cut -f1)
Depends: libc6 (>= 2.34), libx11-6, libx11-xcb1, libxcb1, libxext6, libxrandr2, libxfixes3, libxcomposite1, libxi6, libcairo2, libpango-1.0-0, libpangocairo-1.0-0, libglib2.0-0t64 | libglib2.0-0, libdbus-1-3, libpulse0, ffmpeg
Description: Screenshots and screen recording
 Press Print Screen, drag, and the picture is on your clipboard.
 Press Ctrl+Print Screen to mark it up or to record the screen.
 The bsnap command does it from a terminal, for people and agents.
EOF
dpkg-deb --root-owner-group --build "$deb" "dist/bloodsnap_${version}_amd64.deb"

name="bloodsnap-$version-linux-x86_64"
mkdir "$work/$name"
install -m755 "$exe" "$cli" "$work/$name/"
install -m644 tools/linux/io.github.navinor.bloodsnap.desktop assets/bloodsnap.svg LICENSE "$work/$name/"
tar -C "$work" --owner=0 --group=0 -czf "dist/$name.tar.gz" "$name"
ls -l dist
