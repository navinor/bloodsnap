#!/bin/bash
# Adds the PaddleOCR download to the files of a release, if src/paddle.blood gets it from that release.
set -euo pipefail
cd "$(dirname "$0")/../.."
file=$(sed -n "s#^const URL: .*/download/$1/\(.*\)\"\$#\1#p" src/paddle.blood)
[ -n "$file" ] || exit 0
gh release download paddleocr --pattern "$file" --dir "$2"
hash=$(sha512sum "$2/$file" | cut -d' ' -f1)
grep -q "HASH: str = \"$hash\"" src/paddle.blood || { echo "$file has another hash than src/paddle.blood"; exit 1; }
