#!/bin/bash
# Starts the app the way a person does, without Screen Recording permission, then allows it while the app runs.
# The permission database is only edited here, on a throwaway CI machine. The app never touches it.
source "$(dirname "$0")/checks.sh"
id=io.github.navinor.bloodsnap
running() { pgrep -x bloodsnap > /dev/null || fail "the app is not running: $1"; }
launch_wait() { open -n "$@" "$app"; wait_for 16 pgrep -x bloodsnap; sleep 0.75; }
quit() { killall bloodsnap; wait_for 12 bash -c '! pgrep -x bloodsnap >/dev/null'; }

"$driver" scene 100 120 400 300 moving &
launch_wait --stderr "$out/app.txt"
step 1-first-start 0.5
running "after the first start"
drive key 18 cmd shift
wait_for 12 bash -c "[ \"\$('$driver' windows | grep -c '^Bloodsnap level 8 ')\" = 1 ]"
step 2-shortcut-without-permission 0
same "messages without permission" "$(windows 8)" 1
drive key 53
wait_for 8 bash -c "[ \"\$('$driver' windows | grep -c '^Bloodsnap level 8 ')\" = 0 ]"
step 3-message-closed 0
same "messages after Esc" "$(windows 8)" 0
running "after the message"

grant_screen_permission "$app" "$id" 2
sleep 0.5
drive key 18 cmd shift
drive await
step 4-shortcut-with-permission 0
drive key 53
running "after permission was given"
quit

launch_wait
drive key 18 cmd shift
drive await
step 5-started-again 0
drive key 53
quit

# macOS asks about the microphone. The recording goes on, and after Allow the microphone works by itself.
printf "microphone=on\nsystem_sound=off\n" > "$settings"
play_tone &
pbcopy < /dev/null
launch_wait
drive key 19 cmd shift
drive await
drive click 475 34
begin drag 100 120 499 419
step 6-microphone-question 4
drive allow
step 7-microphone-on 2
pixels "the line through Mic after Allow" "$out/7-microphone-on.png" 357 438 22 24 255 107 94 40 0 0
end key 19 cmd shift
sleep 2.5
drive key 8 cmd
wait_for 12 bash -c "[ -n \"\$('$driver' board '$out/none.png' | sed -n 's/^files: \\[\"\\(.*\\)\"\\]$/\\1/p')\" ]"
cp "$(copied)" "$out/no-microphone.mp4" || fail "nothing was recorded while macOS asked about the microphone"
recorded "the recording with the question" "$out/no-microphone.mp4" 400x300 60 3
within "the microphone after Allow" "$peak" 3000 32768
quit

tccutil reset Microphone $id
launch_wait
drive key 19 cmd shift
drive await
drive click 475 34
drive drag 100 120 499 419
sleep 4
drive refuse
step 7-microphone-refused 2
pixels "the line through Mic after Don't Allow" "$out/7-microphone-refused.png" 357 438 22 24 255 107 94 40 10 100
quit

# The microphone page asks too. The overlay makes room for the question and comes back after the answer.
tccutil reset Microphone $id
launch_wait
drive key 19 cmd shift
drive await
drive click 641 34
drive click 418 93
drive click 330 342
sleep 2
# The question about screen recording can come up behind the overlay or in front of it, and macOS 26 can lose a click then.
# So this clicks the left end of the row, which the question never covers.
[ "$(windows 1000)" = 0 ] || { echo "clicked again"; drive click 418 93; drive click 330 342; }
step 8-page-with-question 2.5
same "overlays while macOS asks" "$(windows 1000)" 0
drive allow
step 8-page-after-allow 2
same "overlays after the answer" "$(windows 1000)" 1
drive click 300 95
drive key 53
drive key 53
sleep 0.5
same "overlays after Back and two Escapes" "$(windows 1000)" 0
quit
killall afplay
rm -f "$settings"
kill $(jobs -p)
[ ! -e "$out/failed.txt" ]
