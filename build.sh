#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=Pawsway.app/Contents
mkdir -p "$app/MacOS" "$app/Resources" .build
cp Famme.jpeg "$app/Resources/"
# Pin the deployment target independently of the installed Swift toolchain.
minimum_macos=12.0
swiftc -target "$(uname -m)-apple-macosx${minimum_macos}" \
  -module-cache-path "$PWD/.build/modules" -O Sources/*.swift -o .build/Pawsway
cp .build/Pawsway "$app/MacOS/Pawsway"
cat > "$app/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Pawsway</string>
<key>CFBundleIdentifier</key><string>local.mintuuu.pet</string>
<key>CFBundleName</key><string>Pawsway</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>${minimum_macos}</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - Pawsway.app
