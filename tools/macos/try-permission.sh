#!/bin/bash
# Starts the app the way a person does, without Screen Recording permission, then allows it while the app runs.
# The permission database is only edited here, on a throwaway CI machine. The app never touches it.
set -u
app=$1 out=$2 drive=$3
id=io.github.navinor.bloodsnap
db="/Library/Application Support/com.apple.TCC/TCC.db"
mkdir -p "$out"
step() { sleep "${2:-0.6}"; screencapture -x "$out/$1.png"; }

open -n "$app"
step 1-first-start 4
"$drive" key 18 cmd shift
step 2-shortcut-without-permission 3
"$drive" windows > "$out/windows.txt"
"$drive" key 53
step 3-message-closed

codesign -d -r- "$app" 2> /dev/null | sed -n 's/^.*designated => //p' | csreq -r- -b "$out/requirement.bin"
sudo sqlite3 "$db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,flags) VALUES ('kTCCServiceScreenCapture','$id',0,2,4,1,X'$(xxd -p "$out/requirement.bin" | tr -d '\n')',0)"
sleep 1
"$drive" key 18 cmd shift
"$drive" await | tee "$out/result.txt"
worked=${PIPESTATUS[0]}
step 4-shortcut-with-permission 0
"$drive" key 53
pgrep -x bloodsnap && echo "the same app is still running" | tee -a "$out/result.txt"
killall bloodsnap
exit $worked
