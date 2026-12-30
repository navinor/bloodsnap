#!/bin/bash
# Uses every drawing tool, a save that fails, the settings and the clip editor.
# The buttons are where the app puts them on a 1024 x 768 screen.
source "$(dirname "$0")/checks.sh"
newest() { ls -t "$1"/* 2> /dev/null | head -1; }
ink="255 81 64 20"

"$driver" scene 100 120 400 300 &
scene=$!
start_app

# The tools next to a shot of the test window: select, pen, highlighter, eraser, shapes, text, blur, crop, color, size, undo, redo.
drive key 19 cmd shift
drive await
drive click 300 270
sleep 0.4
drive click 69 172; drive drag 120 140 240 180
drive click 69 205; drive drag 120 220 280 220
drive click 69 414
step 1-colors 0.3
drive click 69 414
drive click 69 271; drive drag 120 300 220 380
drive click 69 337; drive drag 260 230 340 310
# Clicking Shapes a second time opens the shapes bar; Shift+Tab chooses Arrow, the last button in it.
drive click 69 271; drive click 69 271; drive key 48 shift; drive key 36; drive drag 320 150 460 240
drive click 69 304; drive click 330 330; drive type "Hello é"
step 2-all-tools
shot=$out/2-all-tools.png
pixels "the pen" "$shot" 115 135 130 50 $ink 200 400
pixels "the highlighter" "$shot" 130 215 120 10 255 34 27 12 1000 1200
pixels "the arrow" "$shot" 315 145 150 100 $ink 450 800
pixels "the box" "$shot" 115 295 110 90 $ink 900 1200
pixels "the text" "$shot" 325 325 80 40 $ink 200 500
pixels "pure colors in the middle of the blur" "$shot" 290 260 20 20 255 255 255 5 0 0
drive key 53
drive key 6 cmd
step 3-undone
pixels "the text after undo" "$out/3-undone.png" 325 325 80 40 $ink 0 0
drive click 69 370; drive drag 110 130 480 400
step 4-cropped
drive key 1 cmd
sleep 1
cp "$(newest "$HOME/Pictures/Screenshots")" "$out/saved.png" || fail "nothing was saved"
saved=$out/saved.png
same "saved size" "$(sips -g pixelWidth -g pixelHeight "$saved" | awk '/pixel/ { printf "%s ", $2 }')" "371 271 "
same "saved corners" "$(drive pixels "$saved" 2 2 368 2 2 268 368 268 | sed 's/.*: //' | tr '\n' ',')" "255 0 0,0 255 0,0 0 255,255 255 255,"
pixels "the pen in the saved picture" "$saved" 5 5 130 50 $ink 200 400
pixels "the arrow in the saved picture" "$saved" 205 15 150 100 $ink 450 800

# A save that fails: the message has to be in front of the overlay, and Return has to close it.
chmod 555 "$HOME/Pictures/Screenshots"
drive key 19 cmd shift
drive await
drive click 300 270
sleep 0.4
drive key 1 cmd
step 4-save-failed 2
same "messages after a failed save" "$(windows 8)" 1
pixels "the message in front of the overlay" "$out/4-save-failed.png" 400 332 220 16 0 122 255 40 1500 3520
drive key 36
sleep 1
same "messages after Return" "$(windows 8)" 0
chmod 755 "$HOME/Pictures/Screenshots"
drive key 53
sleep 0.5
same "overlays after Esc" "$(windows 1000)" 0

# The settings, and a new shortcut for quick copy: Control+Option+K.
drive key 19 cmd shift
drive await
drive click 641 34
step 5-settings
drive click 418 93
drive click 512 342
step 5-microphones
drive click 432 218
step 5-another-microphone
grep -q "microphone_id=." "$settings" || fail "the chosen microphone was not saved"

# The speakers and the microphone are the same device. At 200 % a short sound gets louder and louder, but only while the page plays it.
pop() { afplay /System/Library/Sounds/Pop.aiff; }
loudest() { step "$1" 0.4; pixels "the red end of the level in $1" "$out/$1.png" 672 134 12 12 255 59 48 40 "$2" "$3"; }
drive click 634 124
pop
sleep 1.5
loudest 5-not-played 0 0
drive click 702 557
pop
wait_for 12 bash -c "screencapture -x '$out/5-played.png' && [ \"\$('$driver' count '$out/5-played.png' 672 134 12 12 255 59 48 40)\" -ge 60 ]"
pixels "the red end of the level in 5-played" "$out/5-played.png" 672 134 12 12 255 59 48 40 60 144
drive click 702 557
wait_for 12 bash -c "screencapture -x '$out/5-played-no-more.png' && [ \"\$('$driver' count '$out/5-played-no-more.png' 672 134 12 12 255 59 48 40)\" -eq 0 ]"
pixels "the red end of the level in 5-played-no-more" "$out/5-played-no-more.png" 672 134 12 12 255 59 48 40 0 0
drive click 634 326
drive key 53
step 5-settings-again
drive click 331 93
drive click 582 142
step 6-listening 0.3
drive key 40 control option
step 7-new-shortcut
grep -q "quick_key=Control+Option+K" "$settings" || fail "the new shortcut was not saved"
drive key 53
sleep 0.3
drive key 53
sleep 0.5
drive key 40 control option
drive await
step 8-new-shortcut-works 0
drive key 53

# A short clip: cut off its first quarter, draw a box, save it as MP4 (GIF is covered in try-extras.sh).
kill $scene
"$driver" scene 100 120 400 300 moving &
sleep 0.5
rm -f "$HOME/Movies/Screen Recordings"/*
drive key 19 cmd shift
drive await
drive click 484 34
begin drag 100 120 499 419
sleep 4.5
end click 468 450
wait_for 12 bash -c 'ls "$1"/Recording*.mp4 >/dev/null 2>&1' _ "$support/temp"
cp "$support/temp"/Recording*.mp4 "$out/whole.mp4" || fail "there is no recording"
recorded "the whole clip" "$out/whole.mp4" 400x300
whole=$length
drive drag 138 538 216 538
# Clicking Shapes twice opens the shapes bar; Shift+Tab lands on Arrow, the last shape; four Shift+Tabs reaches Box.
drive click 281 246; drive click 281 246
drive key 48 shift; drive key 48 shift; drive key 48 shift; drive key 48 shift; drive key 36
drive drag 400 260 600 420
step 9-trimmed
drive click 843 538
# The index, moov, comes last. Without it the app is still writing the file.
wait_for 48 bash -c 'LC_ALL=C grep -qa moov "$1"/*.mp4 2>/dev/null' _ "$HOME/Movies/Screen Recordings"
sleep 0.5
for file in "$HOME/Movies/Screen Recordings"/*.mp4; do cp "$file" "$out/export.mp4"; done
film "the trimmed clip" "$out/export.mp4" 400x300 "$(echo "$whole * 0.55" | bc)" "$(echo "$whole * 0.9" | bc)"
complete "the trimmed clip"
pixels "the box in the trimmed clip" "$out/export-0.png" 85 45 215 175 255 81 64 40 500 1500
step 12-end
finish
