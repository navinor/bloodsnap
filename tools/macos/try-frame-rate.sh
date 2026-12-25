#!/bin/bash
# How many new pictures a second a bare capture gets from this machine, and how many the app records of the same window.
source "$(dirname "$0")/checks.sh"

"$driver" scene 100 120 400 300 moving &
sleep 1
rate() { awk -v n="$1" -v s="$2" 'BEGIN { printf "%.1f", n / s }'; }
bare() {
  read -r frames different span < <(drive probe 8 "$1")
  echo "bare capture at $1: $(rate "$frames" "$span") pictures a second, $(rate "$different" "$span") of them new"
}
record() {
  drive key 19 cmd shift
  drive await
  drive click 475 34
  drive drag 100 120 499 419
  sleep 13
  drive key 19 cmd shift
  sleep 4
  cp "$support/temp"/Recording*.mp4 "$out/$1.mp4" || fail "there is no recording"
  film "recording $1" "$out/$1.mp4" 400x300 5 12
  echo "the app, recording $1: $(rate "$different" "$length") new pictures a second"
  drive key 53
  sleep 1
}
start_app
bare 60
record 1
bare 60
bare 120
record 2
bare 60
finish
