#!/bin/bash
# Temporary: the countdown with a capture that needs 5 s to start, before and after the fix, and what a normal start costs.
cd "$(dirname "$0")/../.."
replace() { python3 -c 'import sys; p, a, b = sys.argv[1:]; s = open(p).read(); assert s.count(a) == 1, a; open(p, "w").write(s.replace(a, b))' "$@" || exit 1; }
line='    a.countdown_start = os.Clock.now()
'
if [ "$1" = build ]; then
  set -eu
  replace src/macos/stream.blood '    let shared = content(false)?
' '    let _ = Blocks.wait(Blocks.semaphore(0), Blocks.deadline(0, 5_000_000_000))
    let shared = content(false)?
'
  bash tools/macos/package.sh
  mkdir -p slow
  mv dist/Bloodsnap.app slow/after.app
  replace src/app_record.blood "$line" ''
  replace src/app_record.blood '    let path = output.temp_path("Recording", "mp4")?
' "$line"'    let path = output.temp_path("Recording", "mp4")?
'
  git diff src
  bash tools/macos/package.sh
  mv dist/Bloodsnap.app slow/before.app
  git checkout src
  bash tools/macos/package.sh
  exit
fi

set -- "$PWD/dist/Bloodsnap.app/Contents/MacOS/bloodsnap" "$PWD/out/proof" "$PWD/drive"
source tools/macos/checks.sh
"$driver" scene 100 120 400 300 moving clock &
round() { # Name, seconds until the end, pictures or none.
  pbcopy < /dev/null
  drive key 19 cmd shift
  drive await
  drive click 475 34
  "$driver" bar > "$out/bar.txt" & local waiting=$!
  drive drag 100 120 499 419
  wait $waiting
  bar=$(cat "$out/bar.txt")
  if [ "$3" = pictures ]; then
    for n in $(seq 100); do
      at=$(echo "$(drive now) - $bar" | bc)
      [ "$(echo "$at > $2" | bc)" = 1 ] && break
      screencapture -x -R 60,80,480,420 "$out/$1-$(printf %05.2f "$at").png"
      sleep 0.15
    done
  else sleep "$2"; fi
  drive key 19 cmd shift
  sleep 4
  drive key 8 cmd
  sleep 2
  cp "$(copied)" "$out/$1.mp4" || fail "no video of $1"
  read -r first last < <(drive shown "$out/$1.mp4" 1)
  echo "START $1: first picture $(echo "$first - $bar" | bc) s after the bar, video from there $(echo "$last - $first" | bc) s"
  drive key 53
  sleep 1
}
for which in before after; do
  app=$PWD/slow/$which.app/Contents/MacOS/bloodsnap
  start_app
  round $which 11 pictures
  kill $pid; wait $pid 2> /dev/null
done
app=$1
for mic in off on; do
  echo "microphone=$mic" > "$settings"
  start_app
  for i in 1 2 3 4 5 6; do round "microphone-$mic-$i" 6 none; done
  kill $pid; wait $pid 2> /dev/null
done
rm -f "$settings"
kill $(jobs -p)
wait 2> /dev/null
for name in length sources; do bash tools/macos/try-$name.sh "$app" "$PWD/out/$name" "$driver" 2>&1 | grep -E "length is|between|FAILED"; done
clang -fobjc-arc -framework AppKit tools/macos/retina.m -o retina
for i in 1 2; do
  ./retina 120 > displays.txt & retina=$!
  for j in $(seq 30); do grep -q ready displays.txt && break; sleep 0.5; done
  bash tools/macos/try-ended.sh "$app" "$PWD/out/ended-$i" "$driver" $retina 2>&1 | grep -E "ok:|FAILED|error"
  echo "ENDED $i: exit ${PIPESTATUS[0]}"
  sleep 2
done
true
