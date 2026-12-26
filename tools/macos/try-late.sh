#!/bin/bash
# macOS itself ends a recording: its capture service dies, once during a pause, and then the recorded display goes away.
# The clip editor has to open with everything up to then. The main display has to come from the program `retina`, with the process $4.
source "$(dirname "$0")/checks.sh"
display=$4

# Name, seconds of pause, how much longer than the clock the video can be, and what ends the recording.
record() {
  "$driver" scene 100 120 400 300 moving &
  scene=$!
  start_app
  pbcopy < /dev/null
  drive move 300 270
  drive key 19 cmd shift
  drive await
  drive click 690 34
  "$driver" bar > "$out/bar.txt" &
  begin drag 100 120 499 419
  sleep 7
  if [ "$2" != 0 ]; then
    drive click 419 450
    pause=$(drive now)
    sleep "$2"
  fi
  # The driver starts slowly while macOS takes a display away, so it reads the clock before that.
  ended=$(drive now)
  "${@:4}" || fail "$* did not work"
  [ "$2" = 0 ] || paused=$(echo "$ended - $pause" | bc)
  # The clip editor is as wide as the display. A stop that macOS never answers would take five seconds.
  until drive windows | grep -q "^Bloodsnap level 1000 .*Width = 1[0-9][0-9][0-9];" || [ "$(echo "$(drive now) > $ended + 12" | bc)" = 1 ]; do sleep 0.1; done
  within "seconds until the clip editor after $1" "$(echo "$(drive now) - $ended" | bc)" 0 "$(echo "$3 + 4" | bc)"
  sleep 1
  screencapture -x "$out/$1.png"
  drive windows | grep "^Bloodsnap" | tee "$out/$1-windows.txt"
  same "overlays after $1" "$(windows 1000)" 1
  same "messages after $1" "$(windows 8)" 0
  drive key 8 cmd
  sleep 3
  cp "$(copied)" "$out/$1.mp4" || fail "no video after $1"
  time=$(echo "$ended - $began - 3 - $paused" | bc)
  echo "$1: $time s between start and end"
  film "$1" "$out/$1.mp4" 798x598 "$(echo "$time - 1" | bc)" "$(echo "$time + $3" | bc)"
  bar=$(cat "$out/bar.txt")
  echo "PAIR load $LOAD: bar $(echo "$bar - $began" | bc) s after the drag, video $length, short from the drag $(echo "$time - $length" | bc), short from the bar $(echo "$ended - $bar - 3 - $length" | bc)"
  kill $pid $scene
  wait $pid $scene
}
record display-gone 0 3 kill "$display"
grep -q "Height = 768.*Width = 1024" "$out/display-gone-windows.txt" || fail "the clip editor does not fit the display that is left"
[ ! -e "$out/failed.txt" ]
