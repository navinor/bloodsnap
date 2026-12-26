# Shared by the try-*.sh scripts, which get the app, a folder for their results and the test driver.
# A failed check or a failed use of the driver fails the script, but the rest still runs, because runners are scarce.
set -uo pipefail
[ "${RUNNER_ENVIRONMENT:-}" = github-hosted ] || { echo "This empties your recordings folder and the clipboard, and fills the disk. It only runs on a machine from GitHub." >&2; exit 1; }
app=$1 out=$2 driver=$3
support="$HOME/Library/Application Support/Bloodsnap"
settings="$support/settings.ini"
mkdir -p "$out" "$support"
rm -f "$out/failed.txt" "$settings"
# The app keeps a recording that is still on the clipboard, and the next script would find it.
pbcopy < /dev/null
# Only one copy of the app can run, so one that is left over would fail every later script.
trap 'kill $(jobs -p) 2> /dev/null; pkill -f record-session' EXIT

fail() { echo "FAILED: $1" | tee -a "$out/failed.txt" >&2; }
drive() {
  "$driver" "$@" && return
  fail "drive $*"
  [ "$1" = await ] && no_overlay
}
# Says where the app is when a shortcut opened nothing: idle, or waiting for something.
no_overlay() {
  sudo sample "$pid" 1 -file "$out/no-overlay.txt" > /dev/null 2>&1
  grep -m1 -A40 "main-thread" "$out/no-overlay.txt" | cut -c1-160
  # Temporary, for the measurement.
  screencapture -x "$out/no-overlay-1.png"
  log show --last 45s --style compact --info --predicate 'process == "bloodsnap" OR process == "replayd" OR process == "tccd" OR process == "WindowServer"' > "$out/no-overlay.log" 2>&1
  "$driver" move 700 600
  if "$driver" await > /dev/null; then echo "MISS: opened by itself or after a mouse move"
  else
    "$driver" key 19 cmd shift
    if "$driver" await; then echo "MISS: the second press worked"; else echo "MISS: the second press did nothing"; fi
  fi
  screencapture -x "$out/no-overlay-2.png"
}
same() { if [ "$2" = "$3" ]; then echo "ok: $1 is $2"; else fail "$1 is '$2', not '$3'"; fi; }
within() {
  if awk -v n="$2" -v low="$3" -v high="$4" 'BEGIN { exit !(n != "" && n + 0 >= low && n + 0 <= high) }'; then echo "ok: $1 is $2"
  else fail "$1 is '$2', not $3 to $4"; fi
}
step() { sleep "${2:-0.6}"; screencapture -x "$out/$1.png"; }

# Counts the pixels of a color in a part of a picture: name, picture, x y w h, r g b, tolerance, lowest and highest count.
pixels() { within "$1" "$(drive count "${@:2:9}")" "${11}" "${12}"; }
windows() { drive windows | grep -c "^Bloodsnap level $1 "; }

# Reads a whole video: name, file, size, shortest and longest length, frames a second. Leaves the rest behind.
# A recording can have fewer frames than that, because the app leaves some out when the encoder is slow.
film() {
  local rate=${6:-60}
  read -r size length frames different peak codec still < <(drive movie "$2" "${2%.mp4}")
  [ -n "$size" ] || return
  echo "$1: $codec, size $size, $length s, $frames frames, $different of them new, sound peak $peak"
  same "$1 size" "$size" "$3"
  within "$1 length" "$length" "$4" "$5"
  within "$1 frames" "$frames" 10 "$(echo "$length * $rate + 6" | bc)"
  within "$1 new frames" "$different" 10 "$frames"
}
# An export has every frame.
complete() { within "$1 frames without a gap" "$frames" "$(echo "$length * 60 - 6" | bc)" "$(echo "$length * 60 + 6" | bc)"; }

# Start and stop a recording with a use of the driver, and remember when.
begin() { drive "$@"; began=$(drive now) paused=0; }
end() { drive "$@"; ended=$(drive now); }
# The recorder needs a moment to start, and then counts down from 3. Everything after that has to be in the video.
# Name, file, size, frames a second, and the longest time in which the moving test window may stand still.
recorded() {
  local time
  time=$(echo "$ended - $began - 3 - $paused" | bc)
  echo "$1: $time s between start and stop"
  film "$1" "$2" "$3" "$(echo "$time - 1" | bc)" "$(echo "$time + 0.3" | bc)" "${4:-60}"
  within "$1: seconds without a new picture" "$still" 0 "${5:-1}"
}
copied() { drive board "$out/none.png" | sed -n 's/^files: \["\(.*\)"\]$/\1/p'; }

start_app() {
  "$app" 2>> "$out/app.txt" &
  pid=$!
  sleep 2
}
# The recorder is a process of its own, and it stays when the app is killed.
finish() {
  kill -0 "$pid" || fail "the app ended by itself"
  kill $(jobs -p) 2> /dev/null
  pkill -f record-session
  wait 2> /dev/null
  rm -f "$settings"
  cat "$out/app.txt"
  [ ! -e "$out/failed.txt" ]
}
