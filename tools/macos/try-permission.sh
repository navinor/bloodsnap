#!/bin/bash
# Starts the app the way a person does, without Screen Recording permission, then allows it while the app runs.
# The permission database is only edited here, on a throwaway CI machine. The app never touches it.
set -u
app=$1 out=$2 drive=$3
id=io.github.navinor.bloodsnap
db="/Library/Application Support/com.apple.TCC/TCC.db"
mkdir -p "$out"
step() { sleep "${2:-0.6}"; screencapture -x "$out/$1.png"; }
running() { pgrep -x bloodsnap > /dev/null && echo "$1: running" || echo "$1: not running"; }

open -n --stderr "$out/app.txt" "$app"
step 1-first-start 4
running "first start" | tee "$out/result.txt"
"$drive" key 18 cmd shift
step 2-shortcut-without-permission 3
"$drive" windows > "$out/windows.txt"
"$drive" key 53
step 3-message-closed 2
running "message closed" | tee -a "$out/result.txt"

codesign -d -r- "$app" 2> /dev/null | sed -n 's/^.*designated => //p' | csreq -r- -b "$out/requirement.bin"
sudo sqlite3 "$db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,flags) VALUES ('kTCCServiceScreenCapture','$id',0,2,4,1,X'$(xxd -p "$out/requirement.bin" | tr -d '\n')',0)"
sleep 1
"$drive" key 18 cmd shift
"$drive" await | tee -a "$out/result.txt"
worked=${PIPESTATUS[0]}
step 4-shortcut-with-permission 0
"$drive" key 53
running "permission given" | tee -a "$out/result.txt"
cat "$out/app.txt"
killall bloodsnap
sleep 1

# Starts it again, and then an update: the same app with another version number, signed the same way.
try() {
  open -n "$2"
  sleep 3
  "$drive" key 18 cmd shift
  "$drive" await > "$out/await.txt" && echo "$1: captures" | tee -a "$out/result.txt" || echo "$1: does not capture" | tee -a "$out/result.txt"
  running "$1" | tee -a "$out/result.txt"
  step "$1" 0
  "$drive" windows > "$out/$1.txt"
  "$drive" key 53
  killall bloodsnap
  sleep 1
}
try 5-started-again "$app"
cp -R "$app" "$out/../before-update.app"
/usr/libexec/PlistBuddy -c 'Set :CFBundleVersion 99.0.0' "$app/Contents/Info.plist"
codesign --force --sign - "$app"
try 6-after-an-update "$app"
rm -rf "$app"
mv "$out/../before-update.app" "$app"
exit $worked
