#!/bin/bash
# Records a moving window with sound on a CI runner and keeps pictures and videos of each step in $2.
# The buttons are where the app puts them on a 1024 x 768 screen.
set -u
app=$1 out=$2 drive=$3
mkdir -p "$out"
step() { sleep "${2:-0.6}"; screencapture -x "$out/$1.png"; }
copied() { "$drive" board "$out/none.png" | sed -n 's/^files: \["\(.*\)"\]$/\1/p'; }

"$drive" scene 100 120 400 300 moving &
scene=$!
(while true; do afplay /System/Library/Sounds/Submarine.aiff; done) &
sound=$!
"$app" 2> "$out/app.txt" &
pid=$!
sleep 2

"$drive" key 19 cmd shift
"$drive" await | tee "$out/speed.txt"
"$drive" click 475 34
step 1-record-chosen
"$drive" drag 100 120 499 419
step 2-countdown 1
"$drive" apps > "$out/apps.txt"
pgrep -lf bloodsnap >> "$out/apps.txt"
step 3-recording 3
"$drive" click 419 450
step 4-paused 1
"$drive" click 419 450
sleep 1.5
"$drive" click 468 450
step 5-trim 2.5
"$drive" key 49
step 6-playing 1
"$drive" key 49
"$drive" key 8 cmd
sleep 2
"$drive" board "$out/none.png" | tee "$out/copy-mp4.txt"
file=$(copied)
if [ -n "$file" ]; then
  cp "$file" "$out/recording.mp4"
  "$drive" movie "$out/recording.mp4" "$out/frame" | tee "$out/recording.txt"
fi
"$drive" windows > "$out/windows.txt"

alive=0
kill -0 $pid && alive=1 && echo "app is still running" | tee -a "$out/app.txt"
kill $sound $scene
killall afplay
kill $pid
wait $pid
echo "app ended with $?" | tee -a "$out/app.txt"
cat "$out/app.txt"
[ $alive = 1 ]
