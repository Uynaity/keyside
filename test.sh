#!/bin/zsh
# 用法：./test.sh [截图输出目录]。运行前先退出键畔，否则快捷键会被占用。
set -e
cd "$(dirname "$0")"
mkdir -p build
export DEVELOPER_DIR=/Library/Developer/CommandLineTools
swiftc -swift-version 5 -target arm64-apple-macosx27.0 ${$(ls Sources/*.swift):#Sources/main.swift} Tests/main.swift -o build/tests
./build/tests "$@"
