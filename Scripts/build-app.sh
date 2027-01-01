#!/bin/sh
# Local, ad-hoc signed app for Finder or direct launch. No distribution signing.
set -eu
cd "$(dirname "$0")/.."

src_icon="Assets/Icon/AppIcon-1024.png"
icon_msg="Assets/Icon/AppIcon-1024.png must be a regular non-symlink 1024x1024 PNG with alpha"
if [ ! -f "$src_icon" ] || [ -L "$src_icon" ]; then
    echo "build-app: $icon_msg" >&2
    exit 1
fi
if ! icon_info="$(sips -g pixelWidth -g pixelHeight -g hasAlpha "$src_icon" 2>/dev/null)"; then
    echo "build-app: $icon_msg" >&2
    exit 1
fi
icon_w="$(printf '%s\n' "$icon_info" | awk '$1 == "pixelWidth:" { print $2 }')"
icon_h="$(printf '%s\n' "$icon_info" | awk '$1 == "pixelHeight:" { print $2 }')"
icon_a="$(printf '%s\n' "$icon_info" | awk '$1 == "hasAlpha:" { print $2 }')"
if [ "$icon_w" != "1024" ] || [ "$icon_h" != "1024" ] || [ "$icon_a" != "yes" ]; then
    echo "build-app: $icon_msg" >&2
    exit 1
fi

swift build --product LoveLifeDesktop
app=.build/LoveLife.app
[ "$app" = ".build/LoveLife.app" ]
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build --show-bin-path)/LoveLifeDesktop" "$app/Contents/MacOS/"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>local.lovelife.desktop</string>
    <key>CFBundleName</key><string>LoveLife</string>
    <key>CFBundleDisplayName</key><string>爱生活</string>
    <key>CFBundleExecutable</key><string>LoveLifeDesktop</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
</dict>
</plist>
PLIST

icon_dir=".build/icon-build"
iconset="$icon_dir/AppIcon.iconset"
[ "$iconset" = ".build/icon-build/AppIcon.iconset" ]
rm -rf "$iconset"
mkdir -p "$iconset"

sips -s format png -z 16 16 "$src_icon" --out "$iconset/icon_16x16.png" >/dev/null
sips -s format png -z 32 32 "$src_icon" --out "$iconset/icon_16x16@2x.png" >/dev/null
sips -s format png -z 32 32 "$src_icon" --out "$iconset/icon_32x32.png" >/dev/null
sips -s format png -z 64 64 "$src_icon" --out "$iconset/icon_32x32@2x.png" >/dev/null
sips -s format png -z 128 128 "$src_icon" --out "$iconset/icon_128x128.png" >/dev/null
sips -s format png -z 256 256 "$src_icon" --out "$iconset/icon_128x128@2x.png" >/dev/null
sips -s format png -z 256 256 "$src_icon" --out "$iconset/icon_256x256.png" >/dev/null
sips -s format png -z 512 512 "$src_icon" --out "$iconset/icon_256x256@2x.png" >/dev/null
sips -s format png -z 512 512 "$src_icon" --out "$iconset/icon_512x512.png" >/dev/null
sips -s format png -z 1024 1024 "$src_icon" --out "$iconset/icon_512x512@2x.png" >/dev/null

iconutil -c icns "$iconset" -o "$icon_dir/AppIcon.icns"
cp "$icon_dir/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$app" >/dev/null
codesign --verify --strict "$app"
echo "$app"
