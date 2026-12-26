#!/bin/bash
# How many new pictures a second the app records, next to a bare capture that also encodes, of the same window.
# The rule: five pairs of about four seconds each, and the other one goes first in every next pair.
# The median of the app has to reach 80 % of the median of the bare capture. A virtual Mac's encoder is slow and uneven,
# so if five pairs miss that, five more follow, once, and all ten count.
source "$(dirname "$0")/checks.sh"

rate() { awk -v n="$1" -v s="$2" 'BEGIN { printf "%.6f\n", n / s }'; }
short() { printf "%.2f" "$1"; }
bare() {
  read -r frames different span < <(drive probe 4 60 "$out/bare-$1.mp4")
  echo "bare capture with an encoder, $1: $(short "$(rate "$different" "$span")") new pictures a second, $(short "$(rate "$frames" "$span")") in all"
  rate "$different" "$span" >> "$out/bare.txt"
}
app() {
  drive key 19 cmd shift
  drive await
  drive click 475 34
  begin drag 100 120 499 419
  sleep 7
  end key 19 cmd shift
  sleep 3
  cp "$support/temp"/Recording*.mp4 "$out/app-$1.mp4" || fail "there is no recording"
  recorded "the app, $1" "$out/app-$1.mp4" 400x300
  echo "the app, $1: $(short "$(rate "$different" "$length")") new pictures a second, $(short "$(rate "$frames" "$length")") in all"
  rate "$different" "$length" >> "$out/app-rate.txt"
  drive key 53
  sleep 0.5
}
median() { sort -n "$out/$1.txt" | awk '{ v[NR] = $1 } END { print (v[int((NR + 1) / 2)] + v[int(NR / 2) + 1]) / 2 }'; }
share() { rate "$(median app-rate)" "$(median bare)"; }
pairs() {
  for i in $(seq "$1" "$2"); do
    if [ $((i % 2)) = 1 ]; then bare $i; app $i; else app $i; bare $i; fi
  done
}

"$driver" scene 100 120 400 300 moving &
start_app
pairs 1 5
if awk -v n="$(share)" 'BEGIN { exit !(n < 0.8) }'; then
  echo "five pairs give $(share), so five more follow"
  pairs 6 10
fi
echo "medians: the app $(short "$(median app-rate)"), the bare capture with an encoder $(short "$(median bare)")"
within "the app's median as a part of the bare one" "$(share)" 0.8 9
finish
