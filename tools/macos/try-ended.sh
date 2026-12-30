#!/bin/bash
# macOS itself ends a recording: its capture service dies, once during a pause, and then the recorded display goes away.
# The clip editor has to open with everything up to then. The main display has to come from the program `retina`, with the process $4.
source "$(dirname "$0")/checks.sh"
display=$4

# Name, seconds of pause, how long macOS can take to end the recording, and what ends it.
record() {
  "$driver" scene 100 120 400 300 moving &
  scene=$!
  start_app
  pbcopy < /dev/null
  drive move 300 270
  drive key 19 cmd shift
  drive await
  drive click 710 34
  begin drag 100 120 499 419
  sleep 5
  ended=$(drive now)
  "${@:3}" || fail "$* did not work"
  # The clip editor is as wide as the display. A stop that macOS never answers would take five seconds.
  until drive windows | grep -q "^Bloodsnap level 1000 .*Width = 1[0-9][0-9][0-9];" || [ "$(echo "$(drive now) > $ended + 12" | bc)" = 1 ]; do sleep 0.2; done
  within "seconds until the clip editor after $1" "$(echo "$(drive now) - $ended" | bc)" 0 12
  sleep 0.5
  screencapture -x "$out/$1.png"
  drive windows | grep "^Bloodsnap" | tee "$out/$1-windows.txt"
  same "overlays after $1" "$(windows 1000)" 1
  same "messages after $1" "$(windows 8)" 0
  drive key 8 cmd
  wait_for 12 bash -c "[ -n \"\$('$driver' board '$out/none.png' | sed -n 's/^files: \\[\"\\(.*\\)\"\\]$/\\1/p')\" ]"
  cp "$(copied)" "$out/$1.mp4" || fail "no video after $1"
  film "$1" "$out/$1.mp4" 798x598 1 60
  kill $pid $scene
  wait $pid $scene
}
record service-gone 0.3 sudo killall -9 replayd
record display-gone 3 kill "$display"
grep -q "Height = 768.*Width = 1024" "$out/display-gone-windows.txt" || fail "the clip editor does not fit the display that is left"
[ ! -e "$out/failed.txt" ]
