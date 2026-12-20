#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=Mintu.app/Contents
mkdir -p "$app/MacOS" .build
swiftc -module-cache-path "$PWD/.build/modules" -O Sources/*.swift -o .build/Mintu
cp .build/Mintu "$app/MacOS/Mintu"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Mintu</string>
<key>CFBundleIdentifier</key><string>local.mintuuu.pet</string>
<key>CFBundleName</key><string>Mintu</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - Mintu.app
