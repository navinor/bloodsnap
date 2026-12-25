#!/bin/bash
# Uses every drawing tool, the settings and the clip editor on a CI runner, and keeps the results in $2.
# The buttons are where the app puts them on a 1024 x 768 screen.
set -u
app=$1 out=$2 drive=$3
mkdir -p "$out"
step() { sleep "${2:-0.5}"; screencapture -x "$out/$1.png"; }
newest() { ls -t "$1"/* 2> /dev/null | head -1; }

"$drive" scene 100 120 400 300 moving &
scene=$!
"$app" 2> "$out/app.txt" &
pid=$!
sleep 2

# The tools next to a shot of the test window: pen, highlighter, arrow, box, text, blur, crop, color, undo.
"$drive" key 19 cmd shift
"$drive" await | tee -a "$out/speed.txt"
"$drive" click 300 270
sleep 0.4
"$drive" click 69 139; "$drive" drag 120 140 240 180
"$drive" click 69 172; "$drive" drag 120 220 280 220
"$drive" click 69 205; "$drive" drag 320 150 460 240
"$drive" click 69 381
step 1-colors 0.3
"$drive" click 69 381
"$drive" click 69 238; "$drive" drag 120 300 220 380
"$drive" click 69 304; "$drive" drag 260 230 340 310
"$drive" click 69 271; "$drive" click 330 330; "$drive" type "Hello é"
step 2-all-tools
"$drive" key 6 cmd
step 3-undone
"$drive" click 69 337; "$drive" drag 110 130 480 400
step 4-cropped
"$drive" key 1 cmd
sleep 1
file=$(newest "$HOME/Pictures/Screenshots")
echo "saved: $file" | tee "$out/saved.txt"
[ -n "$file" ] && cp "$file" "$out/saved.png"

# A save that fails: the message has to be in front of the overlay, and Return has to close it.
message() { "$drive" windows | grep -q "^Bloodsnap level 8 " && echo "$1: message open" || echo "$1: no message"; }
chmod 555 "$HOME/Pictures/Screenshots"
"$drive" key 19 cmd shift
"$drive" await | tee -a "$out/speed.txt"
"$drive" click 300 270
sleep 0.4
"$drive" key 1 cmd
step 4-save-failed 2
message "save failed" | tee "$out/message.txt"
"$drive" key 36
sleep 1
message "after Return" | tee -a "$out/message.txt"
step 4-message-closed
chmod 755 "$HOME/Pictures/Screenshots"
"$drive" key 53
sleep 0.5
"$drive" windows | grep -q "^Bloodsnap level 1000 " && echo "after Esc: overlay open" | tee -a "$out/message.txt"

# The settings, and a new shortcut for quick copy: Cmd+Option+K.
"$drive" key 19 cmd shift
"$drive" await | tee -a "$out/speed.txt"
"$drive" click 570 34
step 5-settings
"$drive" click 582 598
step 6-listening 0.3
"$drive" key 40 cmd option
step 7-new-shortcut
cp "$HOME/Library/Application Support/Bloodsnap/settings.ini" "$out/"
grep key "$out/settings.ini"
"$drive" key 53
sleep 0.3
"$drive" key 53
sleep 0.5
"$drive" key 40 cmd option
"$drive" await | tee -a "$out/speed.txt"
step 8-new-shortcut-works 0
"$drive" key 53

# A short clip: cut off its first quarter, draw a box, save it as MP4 and GIF.
"$drive" key 19 cmd shift
"$drive" await | tee -a "$out/speed.txt"
"$drive" click 475 34
"$drive" drag 100 120 499 419
sleep 6.5
"$drive" click 468 450
sleep 2.5
"$drive" drag 138 538 216 538
"$drive" click 281 326; "$drive" drag 400 260 600 420
step 9-trimmed
"$drive" click 754 538
sleep 8
"$drive" board "$out/none.png" | tee "$out/gif.txt"
step 10-after-gif
"$drive" click 843 538
sleep 6
for file in "$HOME/Movies/Screen Recordings"/*; do cp "$file" "$out/export.${file##*.}"; done
[ -f "$out/export.mp4" ] && "$drive" movie "$out/export.mp4" "$out/export-frame" | tee "$out/export.txt"
[ -f "$out/export.gif" ] && file "$out/export.gif" | tee -a "$out/export.txt"
step 12-end

alive=0
kill -0 $pid && alive=1 && echo "app is still running" | tee -a "$out/app.txt"
kill $scene $pid
wait $pid
echo "app ended with $?" | tee -a "$out/app.txt"
cat "$out/app.txt"
rm "$HOME/Library/Application Support/Bloodsnap/settings.ini"
grep -q "quick_key=Cmd+Option+K" "$out/settings.ini" || exit 1
grep -q "save failed: message open" "$out/message.txt" && grep -q "after Return: no message" "$out/message.txt" || exit 1
grep -q "overlay open" "$out/message.txt" && exit 1
[ -f "$out/export.mp4" ] && [ -f "$out/export.gif" ] && [ -f "$out/saved.png" ] || exit 1
[ $alive = 1 ]
