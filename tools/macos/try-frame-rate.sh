#!/bin/bash
# How many new pictures a second a bare capture gets from this machine, and how many the app records of the same window.
# The two also run at the same time, so that they share the same load.
source "$(dirname "$0")/checks.sh"

"$driver" scene 100 120 400 300 moving &
sleep 1
rate() { awk -v n="$1" -v s="$2" 'BEGIN { printf "%.2f", n / s }'; }
bare() {
  read -r frames different span < <(drive probe 7 "$1")
  alone=$(rate "$different" "$span")
  echo "bare capture at $1${2:-}: $(rate "$frames" "$span") pictures a second, $alone of them new"
}
record() {
  drive key 19 cmd shift
  drive await
  drive click 475 34
  begin drag 100 120 499 419
  sleep 4
  [ "$1" = alone ] && sleep 9 || bare 60 " during recording $1"
  end key 19 cmd shift
  sleep 4
  cp "$support/temp"/Recording*.mp4 "$out/$1.mp4" || fail "there is no recording"
  recorded "recording $1" "$out/$1.mp4" 400x300
  echo "the app, recording $1: $(rate "$different" "$length") new pictures a second"
  [ "$1" = alone ] || echo "$(rate "$(rate "$different" "$length")" "$alone") of the new pictures of the bare capture" | tee -a "$out/shares.txt"
  drive key 53
  sleep 1
}
start_app
bare 60
record alone
bare 60
record 1
record 2
record 3
# A virtual Mac's encoder has slow moments, but an app that loses pictures by itself would lose them every time.
within "the app's best share of the new pictures" "$(sort -n "$out/shares.txt" | tail -1 | cut -d' ' -f1)" 0.8 2
finish
