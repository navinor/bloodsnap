#!/bin/bash
# Starts the app again and again after a crash during a recording, and presses the shortcut once each time.
source "$(dirname "$0")/checks.sh"

"$driver" scene 100 120 400 300 moving &

crash() {
  start_app
  drive key 19 cmd shift
  drive await
  drive click 475 34
  drive drag 100 120 499 419
  sleep 4.5
  kill -9 $pid
  wait $pid 2> /dev/null
  sleep 1
}
restart() { echo "$1, press $2: $(drive restart "$app" "$2")" | tee -a "$out/restarts.txt"; sleep 1; }

for i in 1 2 3 4 5 6; do
  crash
  restart crash 2
  pkill -f record-session
  sleep 1
done
crash
for i in $(seq 12); do restart recorder-left 2; done
for i in 1 2 3; do for after in 0 0.01 0.03 0.06 0.1 0.2 0.4; do restart recorder-left "+$after"; done; done
pkill -f record-session
sleep 1
for i in $(seq 8); do restart no-recorder 2; done
for after in 0 0.01 0.03 0.06 0.1 0.2 0.4; do restart no-recorder "+$after"; done
echo "how the shortcut worked:"
sed -E 's/, press ([+]?)[^:]*:.* / \1 /' "$out/restarts.txt" | sort | uniq -c
