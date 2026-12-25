#!/bin/bash
# Drags the recording bar from a Retina display to a plain one next to it.
source "$(dirname "$0")/checks.sh"

drive scene 100 120 400 300 moving &
start_app
drive key 19 cmd shift
drive await
step 1-choose 0
drive click 690 34
drive drag 100 120 499 419
step 2-recording 5
read -r x y w h < <(drive bar)
echo "the bar is at $x $y, $w x $h points"
drive drag $((x + 30)) $((y + h / 2)) 1700 300
sleep 1
read -r x y w h < <(drive bar)
echo "after the drag it is at $x $y, $w x $h points"
within "the bar's place" "$x" 1440 3000
screencapture -x -D 2 "$out/3-moved.png"
pixels "the Stop button on the plain display" "$out/3-moved.png" $((x - 1440 + w / 2)) $((y + 180)) $((w / 2)) "$h" 255 107 94 20 5000 16000
finish
