#!/bin/bash
# Records a moving window with sound, with a pause of four seconds.
# The buttons are where the app puts them on a 1024 x 768 screen.
source "$(dirname "$0")/checks.sh"

"$driver" scene 100 120 400 300 moving &
(while true; do afplay /System/Library/Sounds/Submarine.aiff; done) &
start_app

drive key 19 cmd shift
drive await
drive click 475 34
step 1-record-chosen
drive drag 100 120 499 419
chosen=$(drive now)
step 2-countdown 1
pixels "the countdown on the screen" "$out/2-countdown.png" 250 220 46 46 255 255 255 60 60 1000
step 3-recording 3.5
pixels "the border on the screen" "$out/3-recording.png" 97 130 3 280 255 107 94 20 700 840
drive click 419 450
paused=$(drive now)
step 4-paused 4
drive click 419 450
resumed=$(drive now)
sleep 1.5
drive click 468 450
stopped=$(drive now)
step 5-trim 2.5
same "overlays with the clip editor open" "$(windows 1000)" 1
drive key 49
step 6-playing 1
drive key 49
drive key 8 cmd
sleep 2
cp "$(copied)" "$out/recording.mp4" || fail "no video was copied"
film recording "$out/recording.mp4" 400x300 1 "$(echo "$stopped - $chosen - 3 - ($resumed - $paused) + 0.5" | bc)"
within "the sound that played" "$peak" 3000 32768
first=$out/recording-0.png
pixels "red in the first frame" "$first" 0 0 196 146 255 0 0 40 25000 28616
for corner in "0 0" "204 0" "0 154"; do
  pixels "white from the countdown in the first frame at $corner" "$first" $corner 196 146 255 255 255 60 0 5
done
killall afplay
finish
