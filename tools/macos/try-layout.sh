#!/bin/bash
# Uses a shortcut with only Control, then the shortcuts on a Russian keyboard, which types no Latin letters, and on a French one, which types digits with Shift.
source "$(dirname "$0")/checks.sh"

"$driver" scene 100 120 400 300 &
use() {
  drive layout "$1"
  start_app
  drive key "$2" ${@:3}
  drive await
  drive key 53
  sleep 0.5
  drive key 19 cmd shift
  drive await
  drive click 300 270
  sleep 0.5
  pbcopy < /dev/null
  drive key 8 cmd
  sleep 1
  drive board "$out/$1.png"
  same "the picture that Cmd+C copied on $1" "$(sips -g pixelWidth -g pixelHeight "$out/$1.png" | awk '/pixel/ { printf "%s ", $2 }')" "400 300 "
}
echo "quick_key=Control+K" > "$settings"
use US 40 control
kill $pid
wait $pid
echo "quick_key=Cmd+Option+K" > "$settings"
use Russian 40 cmd option
kill $pid
wait $pid
rm "$settings"
use French 18 cmd shift
drive layout US
finish
