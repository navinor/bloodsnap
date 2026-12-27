#!/bin/bash
# Starts the app the way a person does, without Screen Recording permission, then allows it while the app runs.
# The permission database is only edited here, on a throwaway CI machine. The app never touches it.
source "$(dirname "$0")/checks.sh"
id=io.github.navinor.bloodsnap
allow_screen() { sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,flags) VALUES ('kTCCServiceScreenCapture','$id',0,2,4,1,X'$(xxd -p "$out/requirement.bin" | tr -d '\n')',0)"; }
running() { pgrep -x bloodsnap > /dev/null || fail "the app is not running: $1"; }
quit() { killall bloodsnap; sleep 1; }

"$driver" scene 100 120 400 300 moving &
open -n --stderr "$out/app.txt" "$app"
step 1-first-start 4
running "after the first start"
drive key 18 cmd shift
step 2-shortcut-without-permission 3
same "messages without permission" "$(windows 8)" 1
drive key 53
step 3-message-closed 2
same "messages after Esc" "$(windows 8)" 0
running "after the message"

codesign -d -r- "$app" 2> /dev/null | sed -n 's/^.*designated => //p' | csreq -r- -b "$out/requirement.bin"
allow_screen
sleep 1
drive key 18 cmd shift
drive await
step 4-shortcut-with-permission 0
drive key 53
running "after permission was given"
quit

open -n "$app"
sleep 3
drive key 18 cmd shift
drive await
step 5-started-again 0
drive key 53
quit

# macOS asks about the microphone. The recording goes on, and after Allow the microphone works by itself.
printf "microphone=on\nsystem_sound=off\n" > "$settings"
(while true; do afplay /System/Library/Sounds/Submarine.aiff; done) &
pbcopy < /dev/null
open -n "$app"
sleep 3
drive key 19 cmd shift
drive await
drive click 475 34
begin drag 100 120 499 419
step 6-microphone-question 6
drive allow
step 7-microphone-on 3
pixels "the line through Mic after Allow" "$out/7-microphone-on.png" 357 438 22 24 255 107 94 40 0 0
end key 19 cmd shift
sleep 4
drive key 8 cmd
sleep 2
cp "$(copied)" "$out/no-microphone.mp4" || fail "nothing was recorded while macOS asked about the microphone"
recorded "the recording with the question" "$out/no-microphone.mp4" 400x300 60 2
within "the microphone after Allow" "$peak" 3000 32768
quit

tccutil reset Microphone $id
open -n "$app"
sleep 3
drive key 19 cmd shift
drive await
drive click 475 34
drive drag 100 120 499 419
sleep 6
drive refuse
step 7-microphone-refused 3
pixels "the line through Mic after Don't Allow" "$out/7-microphone-refused.png" 357 438 22 24 255 107 94 40 10 100
quit

# The microphone page asks too. The overlay makes room for the question and comes back after the answer.
tccutil reset Microphone $id
open -n "$app"
sleep 3
drive key 19 cmd shift
drive await
drive click 570 34
drive click 512 443
sleep 3
# The question about screen recording comes up behind the overlay, and macOS 26 can lose a click then.
[ "$(windows 1000)" = 0 ] || { echo "clicked again"; drive click 512 443; }
step 8-page-with-question 4
same "overlays while macOS asks" "$(windows 1000)" 0
drive allow
step 8-page-after-allow 3
same "overlays after the answer" "$(windows 1000)" 1
drive click 300 95
drive key 53
drive key 53
sleep 0.5
same "overlays after Back and two Escapes" "$(windows 1000)" 0
quit
killall afplay
rm -f "$settings"

# An update without the certificate: the same app with another version number, signed ad hoc. It needs permission again.
# try-certificate.sh does the same with a certificate.
cp -R "$app" "$out/../before-update.app"
/usr/libexec/PlistBuddy -c 'Set :CFBundleVersion 99.0.0' "$app/Contents/Info.plist"
codesign --force --sign - "$app"
open -n "$app"
sleep 3
drive key 18 cmd shift
"$driver" await && fail "an update signed ad hoc kept the permission"
step 8-after-an-update 0
quit
rm -rf "$app"
mv "$out/../before-update.app" "$app"
kill $(jobs -p)
[ ! -e "$out/failed.txt" ]
