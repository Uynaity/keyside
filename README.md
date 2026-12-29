<div align="center">

<img src="docs/images/logo.png" width="128" alt="键畔的图标">

# 键畔 Keyside

Mac 上的双拼键位提示，跟着光标走

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=for-the-badge&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=for-the-badge&logo=swift&logoColor=white)
[![License: MIT](https://img.shields.io/badge/License-MIT-3DA639?style=for-the-badge)](LICENSE)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/keymap-dark.png">
  <img src="docs/images/keymap-light.png" width="496" alt="自然码键位图：每个键帽上标着字母、声母和韵母">
</picture>

</div>

## 功能

- 用系统自带的简体双拼打字时，键位图自动出现在光标旁
- 避开正在输入的内容和候选词，不抢焦点，点击可穿透
- 点右下角的锁，键位图就一直显示，可以拖到任意位置
- 支持默认、搜狗、拼音加加、微软、小鹤、自然码，默认跟随系统设置
- 按 `⌃⌥K` 随时显示或隐藏，快捷键可修改
- 适配深色和浅色模式

## 安装

需要 macOS 14 或更高版本，支持 Apple 芯片和 Intel。目前只在 macOS 27、Apple 芯片上实测过。

1. 从 [Releases](https://github.com/Uynaity/keyside/releases/latest) 下载 `Keyside-1.0.zip`，解压后将 app 拖入“应用程序”文件夹。
2. 打开它。安装包没有经过 Apple 公证，第一次会被 macOS 拦住：到“系统设置 → 隐私与安全性”，点“仍要打开”。macOS 14 上也可以右键点 app，选“打开”。
3. 按引导完成设置。

也可以自行编译（需要 Swift 6，可用 `xcode-select --install` 安装），生成的 app 在 `build/Keyside.app`：

```bash
git clone https://github.com/Uynaity/keyside.git
cd keyside
./build.sh
```

## 隐私

键畔需要“辅助功能”（部分系统称“无障碍”）权限来定位光标。它不读取你输入的文字，也不联网。

## 开发

```bash
./test.sh   # 运行前先退出键畔
```

- [开发文档](docs/development.md)：设计、架构、签名和诊断日志
- [术语表](GLOSSARY.md)
- [为什么不做成输入法](docs/adr/0001-accessibility-overlay-not-input-method.md)

欢迎提交 [issue](https://github.com/Uynaity/keyside/issues)。

## 许可证

[MIT](LICENSE)
