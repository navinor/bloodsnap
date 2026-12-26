#!/bin/bash
# Compares the length of recordings with the time between start and stop, without the microphone and with it.
# A recorder that freezes loses that time. Each recording has a pause of two seconds, which must not be in the video.
source "$(dirname "$0")/checks.sh"

"$driver" scene 100 120 400 300 moving &
start_app
for i in 1 2 3; do
  for microphone in off on; do
    echo "microphone=$microphone" > "$settings"
    drive key 19 cmd shift
    drive await
    drive click 475 34
    begin drag 100 120 499 419
    sleep 5
    drive click 419 450
    pause=$(drive now)
    sleep 2
    drive click 419 450
    paused=$(echo "$(drive now) - $pause" | bc)
    if [ "$microphone$i" = on3 ]; then sample "$(pgrep -f record-session)" 2 -file "$out/recorder.sample" > /dev/null; else sleep 2; fi
    end click 468 450
    sleep 3
    same "overlays 3 s after Stop, microphone $microphone" "$(windows 1000)" 1
    cp "$support/temp"/Recording*.mp4 "$out/$microphone-$i.mp4" || fail "there is no recording"
    recorded "microphone $microphone, $i" "$out/$microphone-$i.mp4" 400x300
    drive key 53
    sleep 0.5
  done
done
finish
