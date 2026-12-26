#!/bin/bash
# Memory in MB while the overlay follows the mouse, and during a recording of a minute.
source "$(dirname "$0")/checks.sh"
grown() { echo "$1: $2 MB, then $3 MB"; within "$1, MB more" "$(echo "$3 - $2" | bc)" -500 "$4"; }

"$driver" scene 100 120 400 300 moving &
start_app
drive key 19 cmd shift
drive await
drive wander 100
before=$(drive memory $pid)
drive wander 400
grown "400 repaints of the overlay" "$before" "$(drive memory $pid)" 8
drive click 475 34
drive drag 100 120 499 419
sleep 10
recorder=$(pgrep -f record-session)
# The encoder's waiting pictures come and go, so only a rise of the lowest use counts.
lowest() { for i in 1 2 3; do drive memory "$recorder"; sleep 10; done | tee -a "$out/recorder.txt" | sort -n | head -1; }
before=$(lowest)
after=$(lowest)
echo "memory of the recorder every 10 s:" $(cat "$out/recorder.txt")
grown "a minute of recording" "$before" "$after" 10
drive click 468 450
sleep 3
finish
