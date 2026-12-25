#!/bin/bash
# Opens the zip like a browser download, to see what Gatekeeper says about an app without a paid signature.
set -u
zip=$1 out=$2
mkdir -p "$out" "$RUNNER_TEMP/download"
ditto -x -k "$zip" "$RUNNER_TEMP/download"
app=$RUNNER_TEMP/download/Bloodsnap.app
xattr -w com.apple.quarantine "0081;$(printf %x "$(date +%s)");Safari;" "$app"
spctl --status | tee "$out/gatekeeper.txt"
spctl --assess --type execute -vv "$app" 2>&1 | tee -a "$out/gatekeeper.txt"
# open waits until somebody answers the warning.
open "$app" >> "$out/gatekeeper.txt" 2>&1 &
sleep 8
screencapture -x "$out/opened.png"
kill $!
killall bloodsnap CoreServicesUIAgent 2> /dev/null
true
