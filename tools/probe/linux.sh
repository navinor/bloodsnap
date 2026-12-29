#!/bin/bash
# As root in a container. Starts a normal user's desktop session and runs linux.py with the built package.
set -u
if [ "$(id -u)" = 0 ]; then
  mkdir -p /opt/app && tar -xzf /work/dist/*.tar.gz -C /opt/app
  BSNAP=$(echo /opt/app/bloodsnap-*/bsnap)
  export BSNAP
  useradd -m me 2>/dev/null
  exec setpriv --reuid me --regid me --init-groups env HOME=/home/me USER=me bash /work/tools/probe/linux.sh
fi
export XDG_RUNTIME_DIR=/tmp/run-me LANG=C.UTF-8 QT_QPA_PLATFORM=offscreen
mkdir -p -m 700 "$XDG_RUNTIME_DIR"
if [ "$KIND" = chain ]; then
  mkdir -p ~/.config/pipewire/pipewire.conf.d
  cp /work/tools/probe/chain.conf ~/.config/pipewire/pipewire.conf.d/
fi
cd ~ || exit 1
exec dbus-run-session -- xvfb-run -a python3 -u /work/tools/probe/linux.py "$BSNAP"
