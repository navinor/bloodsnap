#!/bin/bash
# Records on a Retina display and on a plain one next to it.
source "$(dirname "$0")/checks.sh"

start_app
# Name, corner of the test window, the Record button, and the size of the video.
record() {
  "$driver" scene "$2" "$3" 400 300 moving &
  scene=$!
  pbcopy < /dev/null
  drive move $(($2 + 200)) $(($3 + 150))
  drive key 19 cmd shift
  drive await
  drive click "$4" "$5"
  drive drag "$2" "$3" $(($2 + 399)) $(($3 + 299))
  sleep 6
  screencapture -x "$out/$1.png" "$out/$1-other.png"
  drive key 19 cmd shift
  sleep 5
  drive key 8 cmd
  sleep 3
  cp "$(copied)" "$out/$1.mp4" || fail "no video of the $1 display was copied"
  film "$1" "$out/$1.mp4" "$6" 0.5 6
  kill $scene
  sleep 0.5
}
record retina 100 120 690 34 798x598
record plain 1600 100 2363 34 400x300
finish
