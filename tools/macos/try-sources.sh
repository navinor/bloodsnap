#!/bin/bash
# Records a window and then the full screen on a CI runner, with the microphone on, and keeps the videos in $2.
# The recording bar lies inside the full screen, so the video shows whether it was left out.
set -u
app=$1 out=$2 drive=$3
settings="$HOME/Library/Application Support/Bloodsnap/settings.ini"
mkdir -p "$out" "$(dirname "$settings")"
echo "microphone=on" > "$settings"

"$drive" scene 100 120 400 300 moving &
scene=$!
"$app" 2> "$out/app.txt" &
pid=$!
sleep 2

record() {
  pbcopy < /dev/null
  "$drive" key 19 cmd shift
  "$drive" await
  "$drive" click 475 34
  "$drive" click "$2" "$3"
  sleep 5
  screencapture -x "$out/$1-recording.png"
  "$drive" windows | grep -i bloodsnap
  signal=bloodsnap.$(sed -n "s/^stop_event=//p" "$HOME/Library/Application Support/Bloodsnap/sessions"/req_*.txt | tail -1)
  echo "before: $(notifyutil -g "$signal")"
  "$drive" key 19 cmd shift
  sleep 1
  sample $pid 1 -file "$out/$1-main.sample" > /dev/null 2>&1
  sample $(pgrep -f record-session | head -1) 1 -file "$out/$1-recorder.sample" > /dev/null 2>&1
  "$drive" windows | grep -i bloodsnap
  echo "set by hand"; notifyutil -s "$signal" 1; notifyutil -g "$signal"
  sleep 5
  "$drive" windows | grep -i bloodsnap
  screencapture -x "$out/$1-clip.png"
  "$drive" key 8 cmd
  sleep 3
  file=$("$drive" board "$out/none.png" | sed -n 's/^files: \["\(.*\)"\]$/\1/p')
  cp "$file" "$out/$1.mp4"
  "$drive" movie "$out/$1.mp4" "$out/$1" | tee "$out/$1.txt"
  "$drive" key 53
  sleep 1
}
record window 300 270
record screen 650 34

alive=0
kill -0 $pid && alive=1
kill $scene $pid
wait $pid
echo "app ended with $?" | tee -a "$out/app.txt"
cat "$out/app.txt"
rm "$settings"
[ $alive = 1 ] && grep -q "size (400.0, 300.0)" "$out/window.txt" && grep -q "size (1024.0, 768.0)" "$out/screen.txt"
