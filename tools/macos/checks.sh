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
  # Where the app is then says why its overlay is missing.
  [ "$1" != await ] || for p in $(pgrep -x bloodsnap); do sudo sample "$p" 1 -file "$out/no-overlay-$p.txt" > /dev/null; done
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
  read -r size length frames different peak codec still first last < <(drive movie "$2" "${2%.mp4}")
  [ -n "$size" ] || return
  echo "$1: $codec, size $size, $length s, $frames frames, $different of them new, sound peak $peak"
  same "$1 size" "$size" "$3"
  within "$1 length" "$length" "$4" "$5"
  within "$1 frames" "$frames" 10 "$(echo "$length * $rate + 6" | bc)"
  within "$1 new frames" "$different" 10 "$frames"
}
# An export has every frame.
complete() { within "$1 frames without a gap" "$frames" "$(echo "$length * 60 - 6" | bc)" "$(echo "$length * 60 + 6" | bc)"; }

# Start and stop a recording with a use of the driver, and remember when. The app counts down from 3 when its bar is on the screen.
begin() {
  "$driver" bar > "$out/bar.txt" &
  local waiting=$!
  drive "$@"
  wait $waiting || fail "no bar"
  began=$(cat "$out/bar.txt") paused=0
}
end() { drive "$@"; ended=$(drive now); }
# When the moving bar of the test window was at a place, nearest to a time.
moment() { awk -v at="$1" -v near="$2" 'BEGIN { d = (at / 100 - near) % 4; if (d < -2) d += 4; if (d >= 2) d -= 4; printf "%.3f", near + d }'; }
# Poll until a command succeeds or the timeout (in quarter-seconds) expires.
wait_for() {
  local limit=$1
  shift
  for _ in $(seq 1 "$limit"); do
    "$@" && return 0
    sleep 0.25
  done
  return 1
}

# A slow start of the capture makes the countdown longer. Everything from the first picture on has to be in the video.
# Name, file, size, frames a second, and the longest time in which the moving test window may stand still.
recorded() {
  local start
  film "$1" "$2" "$3" 1 60 "${4:-60}"
  start=$(echo "$began + 3" | bc)
  [ "$first" = -1 ] || start=$(moment "$first" "$(echo "$ended - $paused - $length" | bc)")
  within "$1: seconds from the bar to the first picture" "$(echo "$start - $began" | bc)" 2.5 10
  within "$1: seconds that are not in the video" "$(echo "$ended - $paused - $start - $length" | bc)" -0.3 1.5
  within "$1: seconds without a new picture" "$still" 0 "${5:-3}"
}
# Plays a steady tone until it is killed. In a sound that fades, a recording of two seconds can miss the loud part.
play_tone() {
  python3 -c 'import math, struct, sys, wave
f = wave.open(sys.argv[1], "wb")
f.setparams((1, 2, 44100, 0, "NONE", None))
f.writeframes(b"".join(struct.pack("<h", round(12000 * math.sin(math.tau * i / 100))) for i in range(100)) * 26460)' "$out/tone.wav"
  while true; do afplay "$out/tone.wav"; done
}
copied() { drive board "$out/none.png" | sed -n 's/^files: \["\(.*\)"\]$/\1/p'; }

# Lets macOS act as if the signed tool or app bundle in $1 has or lacks Screen Recording permission.
grant_screen_permission() {
  local target=$1 client=$2 value=$3
  codesign -d -r- "$target" 2> /dev/null | sed -n 's/^.*designated => //p' | csreq -r- -b "$out/requirement.bin"
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,flags) VALUES ('kTCCServiceScreenCapture','$client',0,$value,4,1,X'$(xxd -p "$out/requirement.bin" | tr -d '\n')',0)"
}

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
