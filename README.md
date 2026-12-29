# 键畔（Keyside）

刚学双拼时，总要停下来查某个韵母在哪个键上。键畔把你正在学的那套双拼键位图放在光标旁边，打字时抬眼就能看到，不会挡住正在输入的内容，也不会抢走光标。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/keymap-dark.png">
  <img src="docs/images/keymap-light.png" width="496" alt="自然码键位图：每个键帽上标着字母、声母和韵母">
</picture>

## 功能

切到系统自带的简体双拼，点进输入框，键位图就会出现；切走输入法或离开输入框，它就隐藏。换行时它跟着光标上下移动，并避开光标所在的行和候选词窗口。

按 `⌃⌥K` 可以随时显示或隐藏它，快捷键能在菜单里改。想看清键位图下面的内容，把鼠标移上去，它会变淡；点击会直接落到下面的窗口。

macOS 自带的六种双拼布局都支持：默认、搜狗、拼音加加、微软、小鹤、常用（即自然码）。键畔默认跟着系统设置走，改了布局，切回别的 app 就会换图；也可以在菜单的“双拼方案”里自己指定。只认系统自带的简体双拼输入法。

## 安装

需要 macOS 14 或更高版本，Apple 芯片和 Intel 都可以。不过我只在 macOS 27、Apple 芯片的机器上实测过，如果在你的 Mac 上有问题，欢迎提 issue。

现在还没有安装包，要自己编译。先装 Xcode 命令行工具（Swift 6 或更高版本）：

```bash
xcode-select --install
```

然后下载并编译：

```bash
git clone https://github.com/Uynaity/keyside.git && cd keyside && ./build.sh
```

编译好后，把 `build/Keyside.app` 拖进“应用程序”文件夹再打开，跟着引导走完就能用，之后它待在菜单栏里。

## 权限和隐私

键畔要靠“辅助功能”权限才能知道光标在哪里。第一次打开时会引导你开启，之后也可以从菜单栏图标进入设置。不授权也能用快捷键，但键位图没法准确地跟着光标。

它只读取控件的类型、位置和选区范围，不读你输入的文字，也不联网。

自己编译的版本默认用临时签名，每次重新编译都得再授权一次。嫌麻烦的话，可以在“钥匙串访问”里创建一个自签名的代码签名证书，以后用 `SIGN_ID="证书名" ./build.sh` 编译。

## 参与开发

跑测试前先退出键畔，不然快捷键会被它占着：

```bash
./test.sh
```

想加一种双拼方案，看[开发文档的架构一节](docs/development.md#4-架构)。[开发文档](docs/development.md)里还有完整的设计和实现细节，用语以[术语表](GLOSSARY.md)为准，为什么不做成输入法见[技术路线的取舍](docs/adr/0001-accessibility-overlay-not-input-method.md)。

如果键位图出现的位置不对，提 issue 时请附上诊断日志。日志只记录 app、控件类型和位置。先退出键畔，再这样启动：

```bash
open build/Keyside.app --args --log /tmp/keyside.log
```

## 许可证

[MIT](LICENSE)
