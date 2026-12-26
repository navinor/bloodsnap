#!/bin/bash
# How many new pictures a second three things get from the same window, in turns: a bare capture, a bare capture with an encoder, and the app.
# The second one shows how many this machine can record at all. A virtual Mac's encoder is slow and uneven.
source "$(dirname "$0")/checks.sh"

"$driver" scene 100 120 400 300 moving &
sleep 1
rate() { awk -v n="$1" -v s="$2" 'BEGIN { printf "%.2f", n / s }'; }
bare() {
  read -r frames different span < <(drive probe 7 60 ${2:-})
  echo "$1: $(rate "$different" "$span") new pictures a second, $(rate "$frames" "$span") in all"
}
best() { sort -n "$out/$1.txt" | tail -1; }
start_app
for i in 1 2 3; do
  bare "bare capture, $i"
  bare "bare capture with an encoder, $i" "$out/bare-$i.mp4"
  rate "$different" "$span" >> "$out/bare.txt"; echo >> "$out/bare.txt"
  drive key 19 cmd shift
  drive await
  drive click 475 34
  begin drag 100 120 499 419
  sleep 11
  end key 19 cmd shift
  sleep 4
  cp "$support/temp"/Recording*.mp4 "$out/app-$i.mp4" || fail "there is no recording"
  recorded "the app, $i" "$out/app-$i.mp4" 400x300 60 2
  echo "the app, $i: $(rate "$different" "$length") new pictures a second, $(rate "$frames" "$length") in all"
  rate "$different" "$length" >> "$out/app-rate.txt"; echo >> "$out/app-rate.txt"
  drive key 53
  sleep 1
done
within "the app's best rate as a part of the best bare one with an encoder" "$(rate "$(best app-rate)" "$(best bare)")" 0.8 9
finish
