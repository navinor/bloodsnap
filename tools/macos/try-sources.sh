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
  drive click 475 34
  drive click "$2" "$3"
  sleep 5
  screencapture -x "$out/$1-recording.png"
  drive key 53
  sleep 1
  drive key 19 cmd shift
  sleep 5
  screencapture -x "$out/$1-clip.png"
  drive key 8 cmd
  sleep 3
  cp "$(copied)" "$out/$1.mp4" || fail "no video of the $1 was copied"
  film "$1" "$out/$1.mp4" "$4" 0.5 5
  drive key 53
  sleep 1
}
record window 300 270 400x300
record screen 650 34 1024x768
pixels "the bar on the screen" "$out/screen-recording.png" 749 708 275 60 255 107 94 20 1500 4000
pixels "the bar in the video" "$out/screen-0.png" 749 708 275 60 255 107 94 20 0 60
pixels "the border on the screen" "$out/screen-recording.png" 0 60 3 600 255 107 94 20 1700 1800
pixels "the border in the video" "$out/screen-0.png" 0 60 3 600 255 107 94 20 0 0

# After a click the bar takes the keyboard, as on Windows: Shift+Tab chooses Stop, and Return presses it.
drive key 19 cmd shift
drive await
drive click 475 34
drive drag 100 120 499 419
sleep 5
drive click 266 450
drive key 48 shift
step bar-with-keyboard 0.3
drive key 36
pressed=$(drive now)
sleep 2
[ "$(windows 1000)" = 1 ] || sample "$(pgrep -f record-session)" 1 -file "$out/after-stop.sample" > /dev/null
for _ in $(seq 30); do [ "$(windows 1000)" = 1 ] && break; sleep 0.5; done
echo "the clip editor was there $(echo "$(drive now) - $pressed" | bc) s after Return"
same "overlays after Stop with the keyboard" "$(windows 1000)" 1
step stopped-with-keyboard 0
drive key 53
sleep 1

drive key 19 cmd shift
drive await
drive click 475 34
drive drag 100 120 499 419
sleep 4.5
kill -9 $pid
sleep 1
start_app
drive key 19 cmd shift
drive await
step after-a-crash 0
drive key 53
finish
