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
  begin drag "$2" "$3" $(($2 + 399)) $(($3 + 299))
  sleep 4.5
  screencapture -x "$out/$1.png" "$out/$1-other.png"
  end key 19 cmd shift
  sleep 2.5
  drive key 8 cmd
  wait_for 12 bash -c "[ -n \"\$('$driver' board '$out/none.png' | sed -n 's/^files: \\[\"\\(.*\\)\"\\]$/\\1/p')\" ]"
  cp "$(copied)" "$out/$1.mp4" || fail "no video of the $1 display was copied"
  film "$1" "$out/$1.mp4" "$6" 1 60
  pixels "green in the $1 recording" "$out/$1-30.png" $7 0 255 0 40 $8
  kill $scene
  sleep 0.5
}
record retina 100 120 637 34 798x598 "405 0 393 295" "109000 115935"
record plain 1600 100 2317 34 400x300 "205 0 195 145" "26000 28275"
finish
