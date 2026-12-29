#!/bin/bash
# "player" plays 440 Hz on the default device. "eq" plays 1000 Hz on another one, the way an equalizer app plays its processed copy.
set -u
mkdir -p made
cp tools/probe/mac.swift made/main.swift
swiftc -O made/main.swift -o probe || exit 1
swiftc -O tools/macos/drive.swift -o drive || exit 1
for name in player eq; do
  mkdir -p "$name.app/Contents/MacOS"
  cp probe "$name.app/Contents/MacOS/$name"
  plist="$name.app/Contents/Info.plist"
  plutil -create xml1 "$plist"
  plutil -insert CFBundleIdentifier -string "test.$name" "$plist"
  plutil -insert CFBundleExecutable -string "$name" "$plist"
  plutil -insert CFBundleName -string "$name" "$plist"
  plutil -insert CFBundlePackageType -string APPL "$plist"
  codesign -s - "$name.app"
done
brew install --quiet blackhole-2ch blackhole-16ch > /dev/null 2>&1
sudo killall coreaudiod
sleep 3
./drive sound "BlackHole 2ch"
hear() {
  ./probe hear "$@" & listening=$!
  for _ in $(seq 40); do kill -0 $listening 2> /dev/null || return; sleep 0.5; done
  echo "$1: no answer"
  kill $listening
}
hear "nothing plays"
open -n player.app --args play 440 "BlackHole 2ch"
sleep 3
hear "a player on the default device"
open -n eq.app --args play 1000 "BlackHole 16ch"
sleep 3
hear "the player, and the equalizer's copy on another device"
hear "the same without the equalizer app" test.eq
pkill -x eq
sleep 1
open -n eq.app --args play 1000 "BlackHole 16ch" menu
sleep 3
hear "an equalizer with an icon in the menu bar"
hear "the same without it" test.eq
pkill -x player
open -n player.app --args play 440 "BlackHole 16ch"
pkill -x eq
sleep 3
hear "a player on a device that isn't the default"
pkill -x player
