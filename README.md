# 键畔（Keyside）

在 Mac 上用双拼打字时，在光标旁边展示一张自然码键位图，适合正在学双拼的人。它不挡住正在输入的内容，也不抢走光标。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/keymap-dark.png">
  <img src="docs/images/keymap-light.png" width="496" alt="自然码键位图：每个键帽上标着字母、声母和韵母">
</picture>

## 功能

- **自动展示**：点进输入框，并且输入法是系统自带的简体双拼时出现，切走输入法或离开输入框就隐藏。
- **跟着光标走**：随光标换行上下移动，避开光标所在行和候选词窗口。
- **快捷键**：按 `⌃⌥K` 随时显示或隐藏，可以在菜单里修改。
- **不碍事**：点击会穿透到下面的窗口，鼠标移上去时键位图变淡。

目前只支持自然码（macOS 的双拼设置里叫“常用”）和系统自带的简体双拼输入法。

## 安装

需要 macOS 14 或更高版本，Apple 芯片和 Intel 都可以。目前只在 macOS 27、Apple 芯片上实测过，在其他环境遇到问题欢迎提 issue。

暂时没有现成的安装包，需要自己编译。先装好 Xcode 命令行工具（Swift 6 或更高版本）：

```bash
xcode-select --install
```

再下载并编译：

```bash
git clone https://github.com/Uynaity/keyside.git && cd keyside && ./build.sh
```

把 `build/Keyside.app` 拖进“应用程序”文件夹后打开，图标会出现在菜单栏。

## 权限和隐私

键畔需要“辅助功能”权限，用来得知光标在哪里。第一次打开时会提示授权，也可以从菜单栏图标里进入设置。没有授权时快捷键仍然可用，但键位图不能准确地跟着光标。

它只读取控件的类型、位置和选区范围，不读取你输入的文字，也不联网。

自己编译的版本默认使用临时签名，每次重新编译后都要重新授权。想省去这一步，可以在“钥匙串访问”里创建一个自签名的代码签名证书，再用 `SIGN_ID="证书名" ./build.sh` 编译。

## 参与开发

运行测试前先退出键畔，否则快捷键会被占用：

```bash
./test.sh
```

- 新增双拼方案：见[开发文档的架构一节](docs/development.md#4-架构)。
- 设计和实现细节：[开发文档](docs/development.md)、[术语表](GLOSSARY.md)、[技术路线的取舍](docs/adr/0001-accessibility-overlay-not-input-method.md)。
- 报告定位问题时，请附上诊断日志。先退出键畔，再用下面的命令启动，日志只含 app、控件类型和位置：

```bash
open build/Keyside.app --args --log /tmp/keyside.log
```

## 许可证

[MIT](LICENSE)
