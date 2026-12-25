#!/bin/bash
# Uses the app on a CI runner and keeps pictures of each step in $2.
set -u
app=$1 out=$2 drive=$3
mkdir -p "$out"
step() { sleep "${2:-0.6}"; screencapture -x "$out/$1.png"; }

"$drive" scene 100 120 400 300 &
scene=$!
"$app" 2> "$out/app.txt" &
pid=$!
sleep 2
step 1-started 0

"$drive" key 18 cmd shift
"$drive" await | tee "$out/speed.txt"
"$drive" move 300 270
step 2-overlay
"$drive" drag 250 200 349 319 hold
step 3-dragging
"$drive" release 349 319
sleep 1
"$drive" board "$out/quick-copy.png" | tee "$out/quick-copy.txt"
"$drive" pixels "$out/quick-copy.png" 0 0 49 69 50 69 49 70 50 70 99 119 | tee -a "$out/quick-copy.txt"

"$drive" key 19 cmd shift
"$drive" await | tee -a "$out/speed.txt"
step 4-full-bar 0
"$drive" click 200 200
step 5-editor
"$drive" windows > "$out/windows.txt"
"$drive" key 53
step 6-closed

alive=0
kill -0 $pid && alive=1 && echo "app is still running" | tee -a "$out/app.txt"
kill $pid $scene
wait $pid
echo "app ended with $?" | tee -a "$out/app.txt"
cat "$out/app.txt"
[ $alive = 1 ]
