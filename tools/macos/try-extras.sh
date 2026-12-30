#!/bin/bash
# HEVC at 120 frames a second, a cropped clip, a clip copied as GIF, and a microphone that hears a sound.
# The buttons are where the app puts them on a 1024 x 768 screen.
source "$(dirname "$0")/checks.sh"

# Saving a clip opens Finder, so each recording gets a new test window in front of it.
wait_copied() { wait_for "$1" bash -c "[ -n \"\$('$driver' board '$out/none.png' | sed -n 's/^files: \\[\"\\(.*\\)\"\\]$/\\1/p')\" ]"; }
record() {
  "$driver" scene 100 120 400 300 moving &
  scene=$!
  start_app
  pbcopy < /dev/null
  drive key 19 cmd shift
  drive await
  drive click 484 34
  begin drag 100 120 499 419
  sleep "${1:-4.5}"
  end key 19 cmd shift
  sleep 2.5
}
stop() { kill $pid $scene; pkill -f record-session; wait $pid; }

printf "codec=HEVC\nfps=120\n" > "$settings"
record
step 1-clip 0
drive key 8 cmd
wait_copied 12
cp "$(copied)" "$out/fast.mp4" || fail "no video was copied"
recorded "HEVC at 120" "$out/fast.mp4" 400x300 120
same "codec" "$codec" hvc1
stop

rm -f "$settings" "$HOME/Movies/Screen Recordings"/*
# The moving bar spends 2 s of its 4 s cycle in the right half, outside the 200x150 crop.
record 6
drive click 281 345
drive drag 362 258 562 408
step 2-cropped
drive click 843 538
# The index, moov, comes last. Without it the app is still writing the file.
wait_for 48 bash -c 'LC_ALL=C grep -qa moov "$1"/*.mp4 2>/dev/null' _ "$HOME/Movies/Screen Recordings"
sleep 0.5
cp "$HOME/Movies/Screen Recordings"/*.mp4 "$out/cropped.mp4" || fail "no cropped clip was saved"
recorded "the cropped clip" "$out/cropped.mp4" 200x150 60 3
complete "the cropped clip"
pixels "red in the cropped clip" "$out/cropped-0.png" 2 2 80 50 255 0 0 40 3000 4000
stop

record
drive click 664 538
wait_copied 32
cp "$(copied)" "$out/copied.gif" || fail "no GIF was copied"
read -r size frames < <(drive gif "$out/copied.gif")
same "copied GIF size" "$size" 400x300
within "copied GIF frames" "$frames" 10 75
gif=$(copied)
stop
start_app
[ -e "$gif" ] || fail "a restart deleted the recording on the clipboard"
kill $pid
wait $pid

printf "microphone=on\nsystem_sound=off\n" > "$settings"
play_tone &
record
drive key 8 cmd
wait_copied 12
cp "$(copied)" "$out/microphone.mp4" || fail "no video was copied"
recorded "the microphone" "$out/microphone.mp4" 400x300
within "the sound from the microphone" "$peak" 3000 32768
killall afplay
finish
