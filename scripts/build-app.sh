#!/bin/sh
# Builds dist/Tug.app and dist/Tug.zip. Usage: scripts/build-app.sh 0.4.0
set -eu
version="${1:?give a version, like 0.4.0}"
cd "$(dirname "$0")/.."

swift build -c release --arch arm64 --arch x86_64
app=dist/Tug.app
rm -rf "$app" dist/Tug.zip
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Tug" "$app/Contents/MacOS/Tug"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>io.github.muhammadusman586.tug</string>
    <key>CFBundleName</key><string>Tug</string>
    <key>CFBundleExecutable</key><string>Tug</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSAppleEventsUsageDescription</key><string>Tug uses this to take you to the terminal tab Claude is waiting in.</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
# Signed without an Apple account, so macOS asks people to confirm the first launch.
codesign --force --sign - "$app"
ditto -c -k --keepParent "$app" dist/Tug.zip
