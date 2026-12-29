#!/bin/zsh
# 用法：./test.sh [截图输出目录]。运行前先退出键畔，否则快捷键会被占用。
set -e
cd "$(dirname "$0")"
source ./toolchain.sh
mkdir -p build
swiftc $SWIFT_FLAGS -target $(uname -m)-apple-macosx$MIN_MACOS ${$(ls Sources/*.swift):#Sources/main.swift} Tests/main.swift -o build/tests
./build/tests "$@"
