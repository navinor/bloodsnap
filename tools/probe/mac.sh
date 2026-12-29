#!/bin/bash
# What a process tap hears next to equalizers of both kinds, and how those look to other processes.
set -u
sdk=$(xcrun --show-sdk-path)/System/Library/Frameworks/CoreAudio.framework/Headers
grep -n -B2 -A12 "kAudioProcessPropertyDevices$\|@constant *kAudioProcessPropertyDevices\|kAudioProcessPropertyIsRunningInput$" "$sdk/AudioHardware.h" | head -60
swiftc -O tools/probe/main.swift -o probe || exit 1
swiftc -O tools/macos/drive.swift -o drive 2> /dev/null || exit 1
for name in player virtual tapping call recorder; do
  mkdir -p "$name.app/Contents/MacOS"
  cp probe "$name.app/Contents/MacOS/$name"
  plist="$name.app/Contents/Info.plist"
  plutil -create xml1 "$plist"
  plutil -insert CFBundleIdentifier -string "test.$name" "$plist"
  plutil -insert CFBundleExecutable -string "$name" "$plist"
  plutil -insert CFBundleName -string "$name" "$plist"
  plutil -insert CFBundlePackageType -string APPL "$plist"
  plutil -insert LSUIElement -bool true "$plist"
  plutil -insert NSAudioCaptureUsageDescription -string "test" "$plist"
  plutil -insert NSMicrophoneUsageDescription -string "test" "$plist"
  codesign -s - "$name.app"
done
brew install --quiet blackhole-2ch blackhole-16ch > /dev/null 2>&1
sudo killall coreaudiod
sleep 3
./drive sound "BlackHole 2ch" > /dev/null
run() { local name=$1; shift; "./$name.app/Contents/MacOS/$name" "$@"; }
limited() {
  "$@" & local p=$!
  for _ in $(seq 24); do kill -0 $p 2> /dev/null || return; sleep 0.5; done
  echo "   no answer from: ${*:2}"
  kill -9 $p
}
look() { echo "== $1"; run recorder list; limited run recorder screen "all"; limited run recorder tap "all"; shift; [ $# = 0 ] || limited run recorder tap "without the equalizer" "$@"; }
stop() { pkill -x virtual; pkill -x tapping; pkill -x call; sleep 1; }

python3 -c 'import math, struct, wave
f = wave.open("tone.wav", "wb")
f.setparams((2, 2, 48000, 0, "NONE", None))
f.writeframes(b"".join(struct.pack("<hh", v, v) for v in (round(6553 * math.sin(math.tau * 440 * i / 48000)) for i in range(1200))) * 40 * 280)'
music() { while true; do afplay tone.wav; done; }
music &
sleep 1
echo "== a tap before anyone allowed it"
limited run recorder tap "no permission"
screencapture -x prompt.png
for db in "/Library/Application Support/com.apple.TCC/TCC.db" "$HOME/Library/Application Support/com.apple.TCC/TCC.db"; do
  echo "-- $db"
  sudo sqlite3 "$db" "SELECT service, client, client_type, auth_value FROM access WHERE service IN ('kTCCServiceScreenCapture','kTCCServiceMicrophone','kTCCServiceAudioCapture')"
  for service in kTCCServiceAudioCapture kTCCServiceMicrophone; do
    sudo sqlite3 "$db" "CREATE TEMP TABLE t AS SELECT * FROM access WHERE service='kTCCServiceScreenCapture' AND auth_value=2; UPDATE t SET service='$service'; INSERT OR REPLACE INTO access SELECT * FROM t;"
    for client in test.player test.virtual test.tapping test.call test.recorder com.bearisdriving.BGM.App; do
      sudo sqlite3 "$db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,flags) VALUES ('$service','$client',0,2,4,1,0)"
    done
  done
done
sudo killall tccd coreaudiod
sleep 4
pkill -x afplay
sleep 1

look "only a player"
run virtual virtual "BlackHole 2ch" "Null Audio Device" &
sleep 1
look "an equalizer with a virtual device" test.virtual
run call call "BlackHole 16ch" "BlackHole 2ch" &
sleep 1
look "and a call" test.virtual
stop
run call call "BlackHole 16ch" "BlackHole 2ch" &
run tapping tapping &
sleep 2
look "an equalizer with a tap, and a call" test.tapping
stop

echo "== Background Music"
brew install --quiet --cask background-music > /dev/null 2>&1 || echo "   did not install"
sudo killall coreaudiod
sleep 3
open -a "Background Music"
sleep 8
screencapture -x background.png
pkill -x afplay
sleep 2
look "the real Background Music" com.bearisdriving.BGM.App
echo "== permission refused"
for db in "/Library/Application Support/com.apple.TCC/TCC.db" "$HOME/Library/Application Support/com.apple.TCC/TCC.db"; do
  sudo sqlite3 "$db" "UPDATE access SET auth_value=0 WHERE service='kTCCServiceAudioCapture'"
done
sudo killall tccd coreaudiod
sleep 4
pkill -x afplay
sleep 1
limited run recorder tap "refused"
mkdir -p out && mv prompt.png background.png out/
kill %1
pkill -x afplay
exit 0
