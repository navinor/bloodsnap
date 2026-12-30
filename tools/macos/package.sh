#!/bin/bash
# Builds dist/Bloodsnap.app and the zip that people download.
# Signs it with MACOS_CERTIFICATE, a base64 .p12, if there is one.
set -eu
cd "$(dirname "$0")/../.."
version=$(sed -n 's/.*NUMBER: str = "\([0-9.]*\)".*/\1/p' src/version.blood)
app=dist/Bloodsnap.app
icons=.build/Bloodsnap.iconset
rm -rf "$app" "$icons"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"

blood build bloodsnap.main --release --opt z --lto full -o "$app/Contents/MacOS/bloodsnap"
ln -s bloodsnap "$app/Contents/MacOS/bsnap"

for size in 16 32 128 256; do
  sips -z $size $size assets/bloodsnap-preview.png --out "$icons/icon_${size}x${size}.png" > /dev/null
done
cp "$icons/icon_32x32.png" "$icons/icon_16x16@2x.png"
cp "$icons/icon_256x256.png" "$icons/icon_128x128@2x.png"
iconutil -c icns "$icons" -o "$app/Contents/Resources/Bloodsnap.icns"

cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>io.github.navinor.bloodsnap</string>
  <key>CFBundleName</key><string>Bloodsnap</string>
  <key>CFBundleExecutable</key><string>bloodsnap</string>
  <key>CFBundleIconFile</key><string>Bloodsnap</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>Bloodsnap adds your microphone to screen recordings when you turn it on.</string>
  <key>NSAudioCaptureUsageDescription</key><string>Bloodsnap records system audio directly before virtual equalizers and audio effects.</string>
</dict>
</plist>
EOF

identity=-
if [ -n "${MACOS_CERTIFICATE:-}" ]; then
  keychain=$PWD/.build/signing.keychain-db
  security delete-keychain "$keychain" 2> /dev/null || true
  security create-keychain -p "" "$keychain"
  trap 'rm -f .build/signing.p12; security delete-keychain "$keychain"' EXIT
  security unlock-keychain -p "" "$keychain"
  echo "$MACOS_CERTIFICATE" | base64 -D > .build/signing.p12
  security import .build/signing.p12 -k "$keychain" -P "$MACOS_CERTIFICATE_PASSWORD" -T /usr/bin/codesign > /dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k "" "$keychain" > /dev/null
  existing=()
  while IFS= read -r line; do
    line=${line#"${line%%[![:space:]]*}"}
    line=${line#\"}
    line=${line%\"}
    if [ -n "$line" ]; then existing+=("$line"); fi
  done < <(security list-keychains -d user)
  security list-keychains -d user -s "$keychain" "${existing[@]+"${existing[@]}"}"
  identity=$(security find-identity "$keychain" | sed -n 's/.*) \([0-9A-F]\{40\}\) .*/\1/p' | head -1)
fi
codesign --force --sign "$identity" "$app"
codesign --verify --strict "$app"
zip="dist/Bloodsnap-v$version-macos-arm64.zip"
ditto -c -k --keepParent "$app" "$zip"
shasum -a 256 "$zip"
