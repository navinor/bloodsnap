#!/bin/bash
# Records a window and then the full screen, with the microphone on. Then the app crashes during a recording and starts again.
# Esc belongs to the app below, so it must not end a recording. The shortcut must.
source "$(dirname "$0")/checks.sh"
echo "microphone=on" > "$settings"

"$driver" scene 100 120 400 300 moving &
start_app

record() {
  pbcopy < /dev/null
  drive key 19 cmd shift
  drive await
  drive click 429 34
  begin click "$2" "$3"
  sleep 4
  screencapture -x "$out/$1-recording.png"
  drive key 53
  sleep 0.5
  if [ "$1" = window ]; then
    # After a click the bar takes the keyboard: Shift+Tab chooses Stop, and Return presses it.
    drive click 266 450
    drive key 48 shift
    step bar-with-keyboard 0.3
    end key 36
  else
    end key 19 cmd shift
  fi
  sleep 2.5
  same "overlays after Stop ($1)" "$(windows 1000)" 1
  screencapture -x "$out/$1-clip.png"
  drive key 8 cmd
  wait_for 12 bash -c "[ -n \"\$('$driver' board '$out/none.png' | sed -n 's/^files: \\[\"\\(.*\\)\"\\]$/\\1/p')\" ]"
  cp "$(copied)" "$out/$1.mp4" || fail "no video of the $1 was copied"
  recorded "$1" "$out/$1.mp4" "$4" 60 3
  drive key 53
  sleep 0.5
}
record window 300 270 400x300
record screen 613 34 1024x768
pixels "the bar on the screen" "$out/screen-recording.png" 749 708 275 60 255 107 94 20 1500 4000
pixels "the bar in the video" "$out/screen-0.png" 749 708 275 60 255 107 94 20 0 60
pixels "the border on the screen" "$out/screen-recording.png" 0 60 3 600 255 107 94 20 1700 1800
pixels "the border in the video" "$out/screen-0.png" 0 60 3 600 255 107 94 20 0 0

drive key 19 cmd shift
drive await
drive click 429 34
drive drag 100 120 499 419
sleep 3.5
kill -9 $pid
sleep 0.5
start_app
drive key 19 cmd shift
drive await
step after-a-crash 0
drive key 53
finish
