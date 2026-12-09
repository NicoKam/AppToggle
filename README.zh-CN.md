# AppToggle

<img src="Resources/AppToggle-preview-256.png" alt="AppToggle 图标" width="96" height="96">

[English](README.md) · **简体中文**

一款 macOS 菜单栏应用：为每个应用设置一个快捷键，用同一个键启动、显示或隐藏它。

## 主要功能

- 全局应用快捷键：未运行时启动，在后台时切到前台，已在前台时隐藏。
- 所有窗口都最小化时恢复窗口，或重新打开窗口已关闭的应用。有全屏窗口的应用不会被隐藏。
- 可选的 AppToggle 设置快捷键，以及登录时启动。
- 设置自动保存在本机，无需账号，不发起网络请求，也不上传遥测数据。

使用 Swift、SwiftUI 和 AppKit 开发。目前应用界面为简体中文。

## 系统要求

- macOS 13 或更新版本。
- 构建需要 Swift 6.2+ 和 macOS SDK，可使用兼容的 Xcode Command Line Tools 或 Xcode；不必安装完整 Xcode。
- 打包可运行的 `.app` 还需要你自己的代码签名证书，以及钥匙串中对应的私钥。仅编译源码不需要证书。

## 从源码构建并启动

目前没有可下载的 Release 安装包，请从源码构建：

```sh
git clone https://github.com/NicoKam/AppToggle.git
cd AppToggle
swift build -c release --product AppToggle
```

依赖已包含在仓库中，构建时无需下载依赖包。

要生成应用包，先查看可用的签名身份：

```sh
security find-identity -v -p codesigning
```

复制**你自己的**签名身份对应的 40 位 SHA-1，然后运行以下命令，在提示时粘贴：

```sh
printf 'Certificate SHA-1: '
read -r identity
printf '%s\n' "$identity" > signing-identity.txt
scripts/build-app.sh
open dist/AppToggle.app
```

`signing-identity.txt` 已被 Git 忽略。脚本要求证书和私钥都可用，不会替你创建证书，也不会退回无签名打包。生成的应用适用于构建这台 Mac 的架构，并非 Universal 双架构包。

本地签名构建未经公证。如果 macOS 拦截了你信任的构建，请通过系统提供的安全确认流程允许打开；不要关闭 Gatekeeper 或清除隔离属性。

## 快速上手

1. 打开 AppToggle 菜单栏菜单 → **设置…**。
2. 点击 **添加应用**，选择一个 `.app`，再点击该行的快捷键框。
3. 按下并松开一个普通键与 Command、Control 或 Option 的组合，也可加 Shift。Esc 取消录制；录制期间不会触发应用切换。
4. 在任意应用中按这个快捷键，即可切换目标应用。修改会自动保存；关闭设置窗口后快捷键仍有效。要停止 AppToggle，请从菜单栏退出。

顶部的 **打开设置快捷键** 用于设置 AppToggle 自己的快捷键，默认留空。它只打开或前置 AppToggle 设置窗口，不隐藏该窗口，也不打开 macOS 系统设置。**X** 清除绑定；每条规则的复选框控制启用或停用。**登录时启动** 可开启自动启动，是否需要批准由 macOS 决定。

### 权限与限制

未获得辅助功能权限时，AppToggle 启动会提示授权。请在 **系统设置 → 隐私与安全性 → 辅助功能** 中启用 AppToggle，以切换运行中的应用和恢复窗口。也可以选择 **稍后**：配置、录制快捷键、打开 AppToggle 设置，以及启动尚未运行的应用仍可使用。不需要输入监控或录屏权限；AppToggle 只读取窗口状态，不读取窗口内容。

窗口切换依赖目标应用提供辅助功能元数据，并遵循 macOS 的空间（Spaces）和台前调度（Stage Manager）行为。无法查询窗口状态时会显示错误，不会猜测应该隐藏或重新打开什么。

绿色勾号表示快捷键注册成功，不代表其他工具无法拦截它。请先停用其他应用的同键绑定；点击规则名称或状态，可查看错误、重试注册，或重新选择移动后的应用。

## 参与贡献

欢迎提交 Issue 和 Pull Request。报告问题时请说明 macOS 版本、复现步骤和预期行为，不要附带私人应用路径或其他敏感数据。开发调试可使用 `scripts/build-app.sh debug`，签名前提相同。

## 许可与致谢

AppToggle 的代码、脚本及正式图标采用 [MIT 许可证](LICENSE)。

由 Sindre Sorhus 开发的 [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) 保留原作者版权与 MIT 许可证，完整通知见 [THIRD-PARTY-LICENSES.txt](THIRD-PARTY-LICENSES.txt)。AppToggle 的许可不替代该第三方通知。
