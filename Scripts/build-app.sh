#!/bin/sh
# Local, ad-hoc signed app for Finder or direct launch. No distribution signing.
set -eu
cd "$(dirname "$0")/.."
swift build --product LoveLifeDesktop
app=.build/LoveLife.app
mkdir -p "$app/Contents/MacOS"
cp "$(swift build --show-bin-path)/LoveLifeDesktop" "$app/Contents/MacOS/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>local.lovelife.desktop</string>
    <key>CFBundleName</key><string>LoveLife</string>
    <key>CFBundleDisplayName</key><string>爱生活</string>
    <key>CFBundleExecutable</key><string>LoveLifeDesktop</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
