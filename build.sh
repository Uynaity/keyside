#!/bin/zsh
# 编译出 build/Keyside.app（中文系统里显示为“键畔”），只需要命令行工具。
# 改过 design/Keyside.icon 后，先用 Xcode 重新生成 design/ 里的 Assets.car 和 Keyside.icns：
#   xcrun actool design/Keyside.icon --compile design --app-icon Keyside --platform macosx \
#     --minimum-deployment-target 27.0 --output-partial-info-plist /dev/null
set -e
cd "$(dirname "$0")"
A=build/Keyside.app
mkdir -p $A/Contents/{MacOS,Resources/{en,zh-Hans}.lproj}
cp design/Assets.car design/Keyside.icns $A/Contents/Resources/
echo 'CFBundleDisplayName = "Keyside"; CFBundleName = "Keyside";' > $A/Contents/Resources/en.lproj/InfoPlist.strings
echo 'CFBundleDisplayName = "键畔"; CFBundleName = "键畔";' > $A/Contents/Resources/zh-Hans.lproj/InfoPlist.strings
cat > $A/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.keyside.mac</string>
<key>CFBundleName</key><string>Keyside</string>
<key>CFBundleDisplayName</key><string>Keyside</string>
<key>LSHasLocalizedDisplayName</key><true/>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleIconFile</key><string>Keyside</string>
<key>CFBundleIconName</key><string>Keyside</string>
<key>CFBundleExecutable</key><string>Keyside</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>27.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
export DEVELOPER_DIR=/Library/Developer/CommandLineTools
swiftc -O -swift-version 5 -target arm64-apple-macosx27.0 Sources/*.swift -o $A/Contents/MacOS/Keyside
# 有本机证书就用它签名，辅助功能授权在重新编译后仍然有效；没有则用临时签名，每次都要重新授权
ID="Shuangpin Local Signing"
security find-certificate -c "$ID" >/dev/null 2>&1 || ID=-
codesign --force --sign "$ID" $A
echo "已生成 $A"
