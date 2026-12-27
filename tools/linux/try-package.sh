#!/bin/bash
# Usage, inside a clean container: try-package.sh DIST OUTDIR [part ...]. Installs the package alone, checks its libraries, then runs smoke.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dist=$1
out=$2
shift 2
if command -v apt-get >/dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    rm -f /etc/apt/apt.conf.d/docker-clean
    apt-get update -qq -o Acquire::Languages=none
    cp "$dist"/bloodsnap_*.deb /tmp/bloodsnap.deb
    apt-get install -y -qq --no-install-recommends /tmp/bloodsnap.deb >/dev/null
    exe=/usr/bin/bloodsnap
else
    dnf install -y -q --setopt=keepcache=True libX11 libX11-xcb libxcb libXext libXrandr libXfixes libXcomposite libXi cairo pango glib2 dbus-libs pulseaudio-libs ffmpeg-free >/dev/null
    tar -xzf "$dist"/*.tar.gz -C /opt
    exe=$(echo /opt/bloodsnap-*/bloodsnap)
fi
. /etc/os-release
echo "== $PRETTY_NAME, $(ldd --version | head -1), $(ffmpeg -version | head -1 | cut -d' ' -f1-3)"
if ldd "$exe" | grep "not found"; then exit 1; fi
echo "ok   every library is there"
if command -v apt-get >/dev/null; then
    apt-get install -y -qq --no-install-recommends xvfb openbox dbus pulseaudio pulseaudio-utils xdotool xclip x11-utils x11-xserver-utils imagemagick libglib2.0-bin python3 python3-dbus python3-gi procps fonts-dejavu-core ${COMPOSITED:+picom feh} >/dev/null
else
    dnf install -y -q --setopt=keepcache=True xorg-x11-server-Xvfb openbox dbus-daemon pulseaudio pulseaudio-utils xdotool xclip xwininfo xmessage xrandr ImageMagick python3-dbus python3-gobject-base procps-ng dejavu-sans-fonts which --allowerasing >/dev/null
fi
bash "$here/smoke.sh" "$exe" "$out" "$@"
