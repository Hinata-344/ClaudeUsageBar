#!/bin/zsh
# 使い方: icon.sh <.app> <SFシンボル> <色1> <色2>
set -e
A="$1"; D="$(cd "$(dirname $0)" && pwd)"
T=$(mktemp -d); I=$T/icon.iconset; mkdir -p $I
swiftc -O "$D/MakeIcon.swift" -o $T/mk && $T/mk $I "$2" "$3" "$4"
cp $I/16.png $I/icon_16x16.png; cp $I/32.png $I/icon_16x16@2x.png; cp $I/32.png $I/icon_32x32.png; cp $I/64.png $I/icon_32x32@2x.png
cp $I/128.png $I/icon_128x128.png; cp $I/256.png $I/icon_128x128@2x.png; cp $I/256.png $I/icon_256x256.png; cp $I/512.png $I/icon_256x256@2x.png
cp $I/512.png $I/icon_512x512.png; cp $I/1024.png $I/icon_512x512@2x.png
mkdir -p "$A/Contents/Resources"; iconutil -c icns $I -o "$A/Contents/Resources/AppIcon.icns"
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$A/Contents/Info.plist" 2>/dev/null || true
codesign --force --sign - "$A"
