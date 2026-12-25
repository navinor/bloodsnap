#!/bin/bash
# Opens the zip like a browser download, to see what Gatekeeper says about an app without a paid signature.
source "$(dirname "$0")/checks.sh"
mkdir -p "$RUNNER_TEMP/download"
ditto -x -k "$app" "$RUNNER_TEMP/download"
copy=$RUNNER_TEMP/download/Bloodsnap.app
xattr -w com.apple.quarantine "0081;$(printf %x "$(date +%s)");Safari;" "$copy"
same "Gatekeeper" "$(spctl --status)" "assessments enabled"
spctl --assess --type execute -vv "$copy" 2>&1 | tee "$out/gatekeeper.txt"
grep -q "rejected" "$out/gatekeeper.txt" || fail "Gatekeeper lets the app through, so the README is wrong"
# open waits until somebody answers the warning.
open "$copy" >> "$out/gatekeeper.txt" 2>&1 &
step opened 8
drive windows | grep -q "^CoreServicesUIAgent " || fail "macOS shows no warning"
pgrep -x bloodsnap && fail "the app runs although nobody allowed it"
kill $!
killall CoreServicesUIAgent
[ ! -e "$out/failed.txt" ]
