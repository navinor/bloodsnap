#!/bin/bash
# Copies a region and opens the editor, on a display with the scale in $4, with the test window at $5 $6.
source "$(dirname "$0")/checks.sh"
scale=${4:-1} left=${5:-100} top=${6:-120}

"$driver" scene "$left" "$top" 400 300 &
start_app
step 1-started 0
drive move $((left + 200)) $((top + 150))

drive key 18 cmd shift
drive await
drive move $((left + 201)) $((top + 151))
step 2-overlay
drive drag $((left + 150)) $((top + 80)) $((left + 249)) $((top + 199)) hold
step 3-dragging
drive release $((left + 249)) $((top + 199))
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
drive click $((left + 100)) $((top + 80))
step 5-editor
same "overlays with the editor open" "$(windows 1000)" 1
drive key 53
step 6-closed
same "overlays after Esc" "$(windows 1000)" 0

# The preview after a quick copy.
kill $pid
wait $pid
rm "$settings"
start_app
drive key 18 cmd shift
drive await
drive drag $((left + 150)) $((top + 80)) $((left + 249)) $((top + 199))
step 7-preview 1
same "windows with the preview open" "$(windows 1000)" 1
sleep 8
same "windows after the preview went away" "$(windows 1000)" 0
finish
