#!/bin/bash
# Fills the disk during a recording. The app has to say so, and neither process may crash.
source "$(dirname "$0")/checks.sh"
image=$RUNNER_TEMP/small.dmg
hdiutil create -size 12m -fs HFS+ -volname small "$image" > /dev/null || exit 1
mkdir -p "$support/temp"
hdiutil attach "$image" -mountpoint "$support/temp" -nobrowse > /dev/null || exit 1

"$driver" scene 100 120 400 300 moving &
start_app
drive key 19 cmd shift
drive await
drive click 475 34
drive drag 100 120 499 419
sleep 5
# The app cleans up files in this folder, but not folders.
mkdir "$support/temp/full"
for size in 64k 4k 512; do dd if=/dev/zero of="$support/temp/full/$size" bs=$size 2> /dev/null; done
df -k "$support/temp" | tail -1
sleep 3
step 1-disk-full 0
[ "$(windows 8)" = 1 ] || drive click 468 450
step 2-stopped 4
same "messages about the full disk" "$(windows 8)" 1
drive key 36
sleep 1
drive key 53
rm -r "$support/temp/full"
drive key 19 cmd shift
drive await
drive key 53
sleep 5
ls ~/Library/Logs/DiagnosticReports/bloodsnap* 2> /dev/null && fail "a process crashed"
finish
code=$?
hdiutil detach -force "$support/temp" > /dev/null
exit $code
