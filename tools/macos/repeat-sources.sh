#!/bin/bash
# Temporary: runs the script that failed once on master again and again, after the same scripts as there.
cd "$(dirname "$0")"
for name in screenshots recording editing; do bash "try-$name.sh" "$1" "$2/$name" "$3" > "$2-$name.txt" 2>&1; echo "$name: exit $?"; done
mkdir -p "$2/miss"
SECONDS=0 runs=0 misses=0
while [ $SECONDS -lt 2040 ]; do
  runs=$((runs + 1))
  bash try-sources.sh "$1" "$2/sources" "$3" > "$2/run.txt" 2>&1
  echo "RUN $runs: exit $?, $(grep -oE 'overlay up after [0-9]+ ms|no overlay after 15 s' "$2/run.txt" | sed -E 's/overlay up after //' | tr '\n' ',')"
  if grep -q FAILED "$2/run.txt"; then
    grep -E "FAILED|MISS" "$2/run.txt"
    [ -e "$2/sources/no-overlay.txt" ] && { misses=$((misses + 1)); grep -A40 main-thread "$2/run.txt"; }
    mkdir "$2/miss/$runs"
    cp "$2/run.txt" "$2"/sources/{no-overlay*,after-a-crash.png,app.txt} "$2/miss/$runs/" 2> /dev/null
    rm -f "$2"/sources/no-overlay*
  fi
done
echo "RESULT: $misses of $runs runs without an overlay"
