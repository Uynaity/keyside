#!/bin/zsh
# 编译成 app，辅助功能权限只授予它自己。重新编译后需要重新授权。
set -e
cd "$(dirname "$0")"
A=CaretProbe.app
mkdir -p $A/Contents/MacOS
cat > $A/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.shuangpin.caretprobe</string>
<key>CFBundleName</key><string>CaretProbe</string>
<key>CFBundleExecutable</key><string>CaretProbe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
DEVELOPER_DIR=/Library/Developer/CommandLineTools swiftc -O -swift-version 5 main.swift -o $A/Contents/MacOS/CaretProbe
codesign --force --sign - $A
codesign --verify $A && echo "built $A"
