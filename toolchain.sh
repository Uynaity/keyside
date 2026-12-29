# 编译设置，由 build.sh 和 test.sh 共用。
MIN_MACOS=14.0
ARCHS=(arm64 x86_64)
SWIFT_FLAGS=(-swift-version 5)
# 默认只用命令行工具；想用 Xcode 时自行设置 DEVELOPER_DIR
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Library/Developer/CommandLineTools}
