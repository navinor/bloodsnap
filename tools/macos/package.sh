#!/bin/bash
# Builds dist/Bloodsnap.app and the zip that people download.
set -eu
cd "$(dirname "$0")/../.."
version=$(sed -n 's/.*NUMBER: str = "\([0-9.]*\)".*/\1/p' src/version.blood)
app=dist/Bloodsnap.app
icons=.build/Bloodsnap.iconset
rm -rf "$app" "$icons"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"

blood build bloodsnap.main -o "$app/Contents/MacOS/bloodsnap"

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
</dict>
</plist>
EOF

codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" "dist/Bloodsnap-v$version-macos-arm64.zip"
(cd dist && shasum -a 256 ./*.zip)
