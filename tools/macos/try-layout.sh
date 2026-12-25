#!/bin/bash
# Uses the shortcuts on a Russian keyboard, which types no Latin letters.
source "$(dirname "$0")/checks.sh"
echo "quick_key=Cmd+Option+K" > "$settings"

drive layout Russian
"$driver" scene 100 120 400 300 &
start_app
drive key 40 cmd option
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
drive board "$out/copy.png"
same "the picture that Cmd+C copied" "$(sips -g pixelWidth -g pixelHeight "$out/copy.png" | awk '/pixel/ { printf "%s ", $2 }')" "400 300 "
drive layout US
finish
