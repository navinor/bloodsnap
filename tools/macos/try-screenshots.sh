#!/bin/bash
# Copies a region and opens the editor, on a display with the scale in $4.
source "$(dirname "$0")/checks.sh"
scale=${4:-1}

"$driver" scene 100 120 400 300 &
start_app
step 1-started 0

drive key 18 cmd shift
drive await
drive move 300 270
step 2-overlay
drive drag 250 200 349 319 hold
step 3-dragging
drive release 349 319
sleep 1
drive board "$out/quick-copy.png"
w=$((100 * scale - scale + 1)) h=$((120 * scale - scale + 1)) x=$((50 * scale)) y=$((70 * scale))
picture=$out/quick-copy.png
same "quick copy size" "$(sips -g pixelWidth -g pixelHeight "$picture" | awk '/pixel/ { printf "%s ", $2 }')" "$w $h "
same "the pixels where the four colors meet" \
  "$(drive pixels "$picture" $((x - 1)) $((y - 1)) $x $((y - 1)) $((x - 1)) $y $x $y | sed 's/.*: //' | tr '\n' ',')" "255 0 0,0 255 0,0 0 255,255 255 255,"
same "overlays after a quick copy" "$(windows 1000)" 0

drive key 19 cmd shift
drive await
step 4-full-bar 0
drive click 200 200
step 5-editor
same "overlays with the editor open" "$(windows 1000)" 1
drive key 53
step 6-closed
same "overlays after Esc" "$(windows 1000)" 0
finish
