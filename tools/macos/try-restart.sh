#!/bin/bash
# Starts the app again and again after a crash during a recording, and presses the shortcut once each time.
source "$(dirname "$0")/checks.sh"

"$driver" scene 100 120 400 300 moving &

# Everything as in try-sources.sh: the microphone, a clip that the app copied before it is killed, and the other recorder still at work.
begin_recording() {
  drive key 19 cmd shift
  drive await
  drive click 475 34
  drive drag 100 120 499 419
  sleep "$1"
}
crash() {
  echo "microphone=$1" > "$settings"
  pbcopy < /dev/null
  start_app
  if [ "$2" = clip ]; then
    begin_recording 5
    drive key 19 cmd shift
    sleep 3
    drive key 8 cmd
    sleep 1.5
  fi
  begin_recording 4.5
  kill -9 $pid
  wait $pid 2> /dev/null
  sleep 1
}
restart() {
  rm -f "$out/miss.sample"
  echo "$1: $(drive restart "$app" 2 "$out/miss.sample")" | tee -a "$out/restarts.txt"
  [ -e "$out/miss.sample" ] && grep -A45 "com.apple.main-thread" "$out/miss.sample" | cut -c1-150
  sleep 0.6
}
again() { pkill -f record-session; sleep 1; }

for i in 1 2 3 4 5 6 7 8; do
  crash on clip
  restart "crash, microphone, clip"
  again
done
crash on clip
for i in $(seq 25); do restart "restart, microphone, clip"; done
again
crash off clip
for i in $(seq 15); do restart "restart, clip"; done
again
crash on none
for i in $(seq 15); do restart "restart, microphone"; done
again
echo "how the shortcut worked:"
sed -E 's/:.* / = /' "$out/restarts.txt" | sort | uniq -c
