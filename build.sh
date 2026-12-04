#!/bin/zsh
set -e
cd "$(dirname $0)"
A="Claude Usage Bar.app"
rm -rf "$A"; mkdir -p "$A/Contents/MacOS"
swiftc -O main.swift Shared/BarRenderer.swift -o "$A/Contents/MacOS/ClaudeUsageBar"
mkdir -p "$A/Contents/Resources"; [ -f logo.png ] || { echo "logo.png (512x512) を配置してください"; exit 1; }; cp logo.png "$A/Contents/Resources/"
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ClaudeUsageBar</string>
<key>CFBundleIdentifier</key><string>local.claude-usage-bar</string>
<key>CFBundleName</key><string>Claude Usage Bar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
T=$(mktemp -d); I=$T/icon.iconset; mkdir -p $I
swiftc -O MakeIcon.swift -o $T/mk && $T/mk logo.png $I
cp $I/16.png $I/icon_16x16.png; cp $I/32.png $I/icon_16x16@2x.png; cp $I/32.png $I/icon_32x32.png; cp $I/64.png $I/icon_32x32@2x.png
cp $I/128.png $I/icon_128x128.png; cp $I/256.png $I/icon_128x128@2x.png; cp $I/256.png $I/icon_256x256.png; cp $I/512.png $I/icon_256x256@2x.png
cp $I/512.png $I/icon_512x512.png; cp $I/1024.png $I/icon_512x512@2x.png
iconutil -c icns $I -o "$A/Contents/Resources/AppIcon.icns"
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$A/Contents/Info.plist"
rm -rf $T
codesign --force --sign - "$A"
echo "Built: $A"
