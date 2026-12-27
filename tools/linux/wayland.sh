#!/bin/bash
# Usage, inside a container of wayland.Dockerfile: wayland.sh OUTDIR PART. Starts GNOME on Wayland and runs one part of wayland.py on it.
set -u
here=$(cd "$(dirname "$0")" && pwd)
out=$1
part=$2
if [ "$(id -u)" = 0 ]; then
    dbus-daemon --system --fork
    mkdir -p "$out" && chmod 777 "$out"
    exec setpriv --reuid me --regid me --init-groups env HOME=/home/me USER=me bash "$0" "$@"
fi
case $part in
    two | gone | gone_left | follows | other_screen | command_line | film_*) monitors=(1280x800 1600x900) ;;
    double | fraction | fraction_old) monitors=(2560x1600) ;;
    *) monitors=(1280x800) ;;
esac
export XDG_RUNTIME_DIR=/tmp/run-me XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=ubuntu:GNOME LANG=C.UTF-8 NO_AT_BRIDGE=1 LIBGL_ALWAYS_SOFTWARE=1
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
mkdir -p -m 700 "$XDG_RUNTIME_DIR"
cd "$HOME" || exit 1
dbus-daemon --session --address="$DBUS_SESSION_BUS_ADDRESS" --nofork >bus.log 2>&1 &
for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/bus" ] && break; sleep 0.05; done
pipewire >/dev/null 2>&1 &
for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/pipewire-0" ] && break; sleep 0.05; done
wireplumber >/dev/null 2>&1 &
pipewire-pulse >/dev/null 2>&1 &
if [ -f /usr/local/share/bloodsnap-wall.png ]; then
    wall=/usr/local/share/bloodsnap-wall.png
else
    wall="$HOME/wall.png"
    convert -size 1280x800 -seed 7 plasma:tomato-steelblue "$wall"
fi
gsettings set org.gnome.desktop.background picture-uri "file://$wall"
# How GNOME before 48 scales in fractions, if the person turned it on.
[ "$part" = fraction_old ] && gsettings set org.gnome.mutter experimental-features "['scale-monitor-framebuffer']"
gsettings set org.gnome.shell welcome-dialog-last-shown-version 99
gnome-shell --headless --unsafe-mode --wayland "${monitors[@]/#/--virtual-monitor=}" >shell.log 2>&1 &
for _ in $(seq 100); do grep -q "Using Wayland display name" shell.log && break; sleep 0.2; done
for _ in $(seq 50); do
    ls "$XDG_RUNTIME_DIR"/.mutter-Xwaylandauth* >/dev/null 2>&1 &&
        gdbus call --session --dest org.gnome.Shell --object-path /org/gnome/Shell --method org.freedesktop.DBus.Peer.Ping >/dev/null 2>&1 &&
        break
    sleep 0.2
done
sleep 1.5
export WAYLAND_DISPLAY=wayland-0 DISPLAY=:0
XAUTHORITY=$(ls "$XDG_RUNTIME_DIR"/.mutter-Xwaylandauth*)
export XAUTHORITY
dbus-update-activation-environment DISPLAY WAYLAND_DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_RUNTIME_DIR
timeout 240 python3 -u "$here/wayland.py" "$out" "$part"
code=$?
[ $code = 0 ] || tail -n 15 shell.log bus.log
exit $code
