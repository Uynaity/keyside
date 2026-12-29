# 编译设置，由 build.sh 和 test.sh 共用。
MIN_MACOS=27.0
SWIFT_FLAGS=(-swift-version 5 -target arm64-apple-macosx$MIN_MACOS)
# 默认只用命令行工具；想用 Xcode 时自行设置 DEVELOPER_DIR
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Library/Developer/CommandLineTools}
