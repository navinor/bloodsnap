#!/bin/bash
# Builds src/macos in a package of its own, with the contract from src/os.blood and none of the Windows code.
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
to=$root/.build/bench
rm -rf "$to"
mkdir -p "$to/src/macos"
cp "$root/tools/macos/bench/package.blood" "$to/"
cp "$root"/tools/macos/bench/src/*.blood "$root"/src/{geometry,settings,mixer}.blood "$to/src/"
cp "$root"/src/macos/*.blood "$to/src/macos/"
sed -E 's/win: [a-z]+\.([A-Za-z]+) = [a-z]+\.[A-Za-z]+ \{\}/macos: macos.\1 = macos.\1 {}/' "$root/src/os.blood" > "$to/src/os.blood"
cd "$to"
blood "$@"
