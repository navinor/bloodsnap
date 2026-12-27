#!/bin/bash
# Uses the command line the way an agent does, then from Terminal without permission and with it.
source "$(dirname "$0")/checks.sh"
bsnap=$(dirname "$app")/bsnap
made=$out/made
mkdir -p "$made"
run() { said=$("$bsnap" "$@" 2> "$out/errors.txt"); code=$?; errors=$(cat "$out/errors.txt"); }
refused() { local want=$1 reason=$2; shift 2; run "$@"; same "the code of bsnap $*" "$code" "$want"; same "its output" "$said" ""; [[ $errors == "bsnap: "*"$reason"* ]] && echo "ok: $errors" || fail "bsnap $* said '$errors'"; }
colors() { drive pixels "$1" "${@:2}" | sed 's/.*: //' | tr '\n' ','; }
four="255 0 0,0 255 0,0 0 255,255 255 255,"

"$driver" scene 100 120 400 300 & scene=$!
drive move 900 700
sleep 2
run screens
same "screens" "$said" $'1\t0,0,1024,768'
for line in "windows" "shot -o $made/a.png" "record --seconds 1 -o $made/a.mp4"; do refused 1 "Captures from the command line are off. To allow them, click the Bloodsnap icon in the menu bar" $line; done
same "files after that" "$(ls "$made")" ""
echo "agent_capture=on" > "$settings"
run windows
window=$(echo "$said" | awk -F'\t' '$2 == "100,120,400,300" { print $1; exit }')
echo "$said"
[ -n "$window" ] || fail "the test window is not in the list"
same "the test window's name" "$("$bsnap" windows --json | plutil -convert json -o - - | grep -c '"title"')" 1

run shot -o "$made/screen.png"
same "the path of the picture" "$said" "$made/screen.png"
same "the four colors on the screen" "$(colors "$made/screen.png" 299 269 300 269 299 270 300 270)" "$four"
run shot --region 200,200,200,150 -o "$made/region.png" --json
same "what --json says" "$said" "{\"path\":\"$made/region.png\",\"width\":200,\"height\":150}"
same "the four colors in the region" "$(colors "$made/region.png" 99 69 100 69 99 70 100 70)" "$four"
"$driver" scene 50 80 500 400 moving & cover=$!
sleep 1
run shot --window "$window" -o "$made/window.png" --json
same "the size of a covered window" "${said#*,}" '"width":400,"height":300}'
same "the four colors of a covered window" "$(colors "$made/window.png" 199 149 200 149 199 150 200 150)" "$four"
kill $cover

refused 1 "no screen 9" shot --screen 9 -o "$made/a.png"
refused 1 "no window" shot --window 999999 -o "$made/a.png"
refused 1 "one screen" shot --region 1000,0,100,10 -o "$made/a.png"
refused 1 "no folder" shot -o "$made/none/a.png"
refused 1 "not a folder" shot -o "$made/screen.png/a.png"
refused 2 "-o" shot -o ""
refused 2 "--seconds" record

"$driver" scene 520 120 400 300 moving & moving=$!
sleep 1
run record --seconds 3 --region 520,120,400,300 -o "$made/film.mp4" --json
echo "$said $errors"
film "the recording" "$made/film.mp4" 400x300 2.95 3.05
run microphones
echo "$said"
same "default is microphone 0" "$(printf '%s\n' "$said" | grep -c $'^0\tdefault$')" 1
same "the two test microphones in the list" "$(printf '%s\n' "$said" | grep -c $'^[1-9][0-9]*\tBlackHole \\(2\\|16\\)ch$')" 2
bh2_id=$(printf '%s\n' "$said" | awk -F'\t' '$2 == "BlackHole 2ch" { print $1; exit }')
refused 1 "no microphone" record --seconds 1 --microphone "Nobody" -o "$made/a.mp4"
refused 1 "no microphone 99" record --seconds 1 --microphone 99 -o "$made/a.mp4"
(while true; do afplay /System/Library/Sounds/Submarine.aiff; done) & playing=$!
hear() { run record --seconds 3 --region 520,120,400,300 -o "$made/$1.mp4" "${@:4}"; film "$1" "$made/$1.mp4" 400x300 2.95 3.05; within "the loudest sound of $1" "$peak" "$2" "$3"; }
hear silent 0 0
hear speakers 3000 32768 --sound
hear microphone 3000 32768 --microphone "BlackHole 2ch" --volume 100
loud=$peak
hear quieter 1 32768 --microphone "$bh2_id" --volume 10
within "the part that 10 % leaves" "$(echo "scale=3; $peak / $loud" | bc)" 0.07 0.14
hear the-other-one 0 10 --microphone "BlackHole 16ch"
hear default 3000 32768 --microphone 0
kill $playing
killall afplay
for how in INT TERM HUP QUIT; do
  "$bsnap" record --seconds 20 -o "$made/stopped.mp4" > "$out/stopped.txt" 2>&1 & recording=$!
  sleep 3
  ls "$made" | grep -q "stopped.mp4.*part" || fail "no recording to stop with $how"
  kill -$how $recording
  wait $recording
  same "the code after $how" $? 1
  grep -q "^bsnap: stopped" "$out/stopped.txt" || fail "$how: $(cat "$out/stopped.txt")"
  same "files left after $how" "$(ls "$made" | grep -c stopped)" 0
done
run record --seconds 2 --region 520,120,400,300 -o "$made/film.gif"
same "the path of the GIF" "$said" "$made/film.gif"
read -r size frames < <(drive gif "$made/film.gif")
same "GIF size" "$size" 400x300
within "GIF frames" "$frames" 2 120
busy=$("$bsnap" windows | awk -F'\t' '$2 == "520,120,400,300" { print $1; exit }')
"$bsnap" record --seconds 30 --window "$busy" -o "$made/ended.mp4" --json > "$out/ended.txt" 2> "$out/ended-errors.txt" & recording=$!
sleep 4
kill $moving
wait $recording
same "the code after the window closed" $? 0
cat "$out/ended.txt" "$out/ended-errors.txt"
within "the length after the window closed" "$(sed 's/.*"seconds":\([0-9.]*\)}/\1/' "$out/ended.txt")" 1 6
same "parts left" "$(ls "$made" | grep -c part)" 0
same "processes left" "$(pgrep -x bsnap | wc -l | tr -d ' ')" 0

# macOS asks for the permission of the app that started bsnap, which is Terminal here.
terminal() {
  local name=$1
  shift
  rm -f "$out/$name.txt"
  printf '#!/bin/bash\n"%s" %s > "%s" 2>&1\necho "code $? after $SECONDS s" >> "%s"\n' "$bsnap" "$*" "$out/$name.txt" "$out/$name.txt" > "$out/$name.command"
  chmod +x "$out/$name.command"
  open -a Terminal "$out/$name.command"
  for i in $(seq 60); do grep -q "^code" "$out/$name.txt" 2> /dev/null && break; sleep 0.5; done
  screencapture -x "$out/$name-screen.png"
  echo "$name: $(cat "$out/$name.txt")"
}
no_permission() {
  terminal "$@"
  grep -q "the app that runs bsnap" "$out/$1.txt" && grep -qE "^code 1 after [0-9] s" "$out/$1.txt" || fail "$1 has no clear message, another code or takes too long"
  [ ! -e "$made/$1.png" ] && [ ! -e "$made/$1.mp4" ] || fail "$1 made a file"
}
sudo tccutil reset ScreenCapture com.apple.Terminal
no_permission never-asked shot -o "$made/never-asked.png"
killall Terminal
grant_screen_permission /System/Applications/Utilities/Terminal.app com.apple.Terminal 0
sleep 1
no_permission refused shot --window "$window" -o "$made/refused.png"
no_permission refused-recording record --seconds 2 -o "$made/refused-recording.mp4"
killall Terminal
grant_screen_permission /System/Applications/Utilities/Terminal.app com.apple.Terminal 2
sleep 1
terminal allowed shot --window "$window" -o "$made/allowed.png"
grep -q "^code 0" "$out/allowed.txt" || fail "Terminal with permission"
same "the four colors in Terminal's picture" "$(colors "$made/allowed.png" 199 149 200 149 199 150 200 150)" "$four"
killall Terminal
kill $scene
[ ! -e "$out/failed.txt" ]
