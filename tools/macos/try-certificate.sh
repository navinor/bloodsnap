#!/bin/bash
# Signs two different builds with one throwaway certificate. The permission given to the first has to work for the second.
source "$(dirname "$0")/checks.sh"
cd "$(dirname "$0")/../.."
id=io.github.navinor.bloodsnap
work=$RUNNER_TEMP/certificate
mkdir -p "$work"
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=Bloodsnap test" -keyout "$work/key.pem" -out "$work/cert.pem" \
  -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" 2> /dev/null
openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" -out "$work/cert.p12" -passout pass:throwaway \
  -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1
export MACOS_CERTIFICATE_PASSWORD=throwaway
MACOS_CERTIFICATE=$(base64 -i "$work/cert.p12")
export MACOS_CERTIFICATE
needs() { codesign -d -r- "$app" 2> /dev/null | sed -n 's/^.*designated => //p'; }
hash() { codesign -dvvv "$app" 2>&1 | sed -n 's/^CDHash=//p'; }
captures() {
  open -n "$app"
  sleep 3
  drive key 18 cmd shift
  drive await
  step "$1" 0
  drive key 53
  killall bloodsnap
  sleep 1
}

cp -R dist "$work/dist"
bash tools/macos/package.sh || fail "the first build could not be signed"
first=$(needs) first_hash=$(hash)
echo "it needs: $first"
needs | csreq -r- -b "$out/requirement.bin"
tccutil reset ScreenCapture $id
sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,flags) VALUES ('kTCCServiceScreenCapture','$id',0,2,4,1,X'$(xxd -p "$out/requirement.bin" | tr -d '\n')',0)"
captures 1-first-build

sed -i '' 's/NUMBER: str = "[0-9.]*"/NUMBER: str = "99.0.0"/' src/version.blood
bash tools/macos/package.sh || fail "the second build could not be signed"
git checkout src/version.blood
same "what the second build needs" "$(needs)" "$first"
[ "$(hash)" != "$first_hash" ] || fail "both builds are the same"
captures 2-second-build
rm -rf dist
mv "$work/dist" dist
[ ! -e "$out/failed.txt" ]
