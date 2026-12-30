#!/bin/bash
# Usage: smoke.sh EXE OUTDIR [part ...]. Runs each part of smoke.py on a virtual desktop of its own, one per processor core at a time.
# COMPOSITED=1 runs picom on them, like most real desktops.
set -u
here=$(cd "$(dirname "$0")" && pwd)
exe=$(realpath "$1")
out=$(realpath -m "$2")
shift 2
parts=("$@")
[ ${#parts[@]} -gt 0 ] || parts=(quick preview editor preferences tray record full_screen window trim gif command_line microphone effects)

wall_dir=$(mktemp -d /tmp/bloodsnap-wall.XXXXXX)
trap 'rm -rf "$wall_dir"' EXIT
convert -size 1280x800 -seed 7 plasma:tomato-steelblue -fill white -pointsize 40 -annotate +100+200 'Known wallpaper' "$wall_dir/wall.png"

desktop() {
    local part=$1 dir
    dir=$(mktemp -d /tmp/bloodsnap-desk.XXXXXX)
    exec 3>"$dir/display"
    Xvfb -displayfd 3 -screen 0 1280x800x24 +extension Composite >/dev/null 2>&1 &
    local jobs=($!)
    for _ in $(seq 100); do [ -s "$dir/display" ] && break; sleep 0.05; done
    export DISPLAY=":$(cat "$dir/display")" PULSE_RUNTIME_PATH="$dir/pulse"
    export DBUS_SESSION_BUS_ADDRESS="unix:path=$dir/bus"
    dbus-daemon --session --address="$DBUS_SESSION_BUS_ADDRESS" --nofork >/dev/null 2>&1 &
    jobs+=($!)
    # The stock openbox settings use Print Screen themselves, and animate a window that is minimized.
    echo '<openbox_config xmlns="http://openbox.org/3.4/rc"><theme><animateIconify>no</animateIconify></theme><keyboard></keyboard></openbox_config>' >"$dir/rc.xml"
    openbox --config-file "$dir/rc.xml" >/dev/null 2>&1 &
    jobs+=($!)
    mkdir -p "$dir/pulse"
    pulseaudio --exit-idle-time=-1 -n -F "$here/pulse.pa" >/dev/null 2>&1 &
    jobs+=($!)
    if [ -n "${COMPOSITED:-}" ]; then
        feh --no-fehbg --bg-fill "$wall_dir/wall.png"
        picom --config /dev/null --backend xrender >/dev/null 2>&1 &
        jobs+=($!)
        sleep 0.5
    else
        display -window root "$wall_dir/wall.png"
    fi
    timeout 100 python3 "$here/smoke.py" "$exe" "$out" "$part" >"$dir/log" 2>&1
    local code=$?
    kill "${jobs[@]}" 2>/dev/null
    cat "$dir/log"
    rm -r "$dir"
    return $code
}

running=0
failed=0
for part in "${parts[@]}"; do
    if [ $running -ge "$(nproc)" ]; then
        wait -n || failed=1
        running=$((running - 1))
    fi
    desktop "$part" &
    running=$((running + 1))
done
for _ in $(seq $running); do wait -n || failed=1; done
exit $failed
