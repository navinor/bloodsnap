#!/bin/bash
# Writes SHA512SUMS.txt for the files in a folder, and signs it with UPDATE_KEY for the updater.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
printf '%s\n' "$UPDATE_KEY" > "$work/key.pem"

# Installed copies refuse every update that another key signed.
public=$(openssl pkey -in "$work/key.pem" -pubout -outform DER | tail -c 32 | od -An -tx1 | tr -d ' \n')
grep -q "KEY: str = \"$public\"" src/update.blood

(cd "$1" && sha512sum -- *) > "$work/SHA512SUMS.txt"
openssl pkeyutl -sign -rawin -inkey "$work/key.pem" -in "$work/SHA512SUMS.txt" -out "$work/SHA512SUMS.txt.sig"
install -m644 "$work/SHA512SUMS.txt" "$work/SHA512SUMS.txt.sig" "$1/"
