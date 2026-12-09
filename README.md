# AppToggle 1.0.1（构建 9）

免费的 macOS 菜单栏应用：用同一个快捷键启动、激活或隐藏指定应用。无需账号，不联网、不上传数据、不限制规则数。配置和未运行目标启动不需要权限；识别全屏/关闭窗口并恢复最小化需要 AppToggle 的辅助功能权限，不需要输入监控或录屏。

## 启动与配置

1. 使用内测 ZIP 时按下方 **跨设备内测安装** 的三步流程安装，再打开 `/Applications/AppToggle.app`；源码开发者可按 **构建与验证** 操作。每次启动完成后检查实际辅助功能权限，未授权时主动显示原生提示，按钮为 **去授权**、**稍后**。**去授权** 只打开系统设置，开关仍由你启用；**稍后** 可继续配置、录制与启动未运行应用，同次启动不因反复激活或按快捷键再次弹框，下次仍未授权启动会再引导。已有有效许可时不弹框，仅显示菜单栏；手动打开设置可配置应用。
2. 菜单栏 → **设置…** → **添加应用**。选择 `.app`，点击该行 **录制快捷键**。按下并松开一个键与 Command、Control 或 Option 的组合，可额外加 Shift。Esc 取消；录制期间不会切换任何应用。仅修饰键、Shift 加普通键、单独 Fn、Caps Lock、媒体键、左右修饰键分别绑定不支持。
   设置显示时暂时进入正常应用模式，具有原生应用菜单和 Dock 图标；失焦、选择器、最小化或隐藏不会退出该模式。仅关闭设置窗口时恢复菜单栏后台模式、不占 Dock；重开复用同一个原生窗口。位置由系统默认机制管理，App 不指定坐标、不在每次重开时居中或改尺寸；首次位置及屏幕变化由系统决定。
   每个应用默认一行，顺序为启用复选框、图标、应用名、快捷键、固定状态槽、删除；复选框不是选择框。快捷键框、状态与删除列尺寸固定。真实注册成功为绿色勾号，失败为警告图标，未绑定/停用为中性图标；点击名称或状态查看详情并重试/重选，不默认增行或移列。登录启动复选框在文字前；辅助功能勾号与快捷键注册勾号是独立状态。
   空绑定显示“录制快捷键”；实际录制显示“按下快捷键”，仅当前快捷键框显示系统强调色圆角轮廓。录完、Esc取消、X清除或失焦后恢复普通边框，框和固定列尺寸不变。
   顶部 **打开设置快捷键** 默认未设置，不自动占用按键。点击该框录制或修改，用 **X** 清除；设定后即使其他应用在前台，也能打开或前置 AppToggle 自己的设置窗口，复用已有窗口，不隐藏它、不打开 macOS 系统设置，无需辅助功能权限。重绑后旧键失效，清除后注销，跨重启保留；与应用规则共用录制仲裁、冲突与系统保留组合检查，录制时不触发设置展示或应用切换，不会覆盖其他规则。
3. 再按该组合：未运行时启动；普通窗口后台激活，隐藏时显示并激活；普通前台窗口隐藏整个应用。任一普通窗口全屏时，前台保持显示，后台切到目标；所有普通窗口最小化时恢复；公开 AX 成功确认窗口已关闭但进程仍在时标准 open/reopen。全屏与普通窗口混合也不会应用级隐藏全屏窗口。启用、停用、更换键和删除立即生效。关闭设置不退出；菜单栏 **退出 AppToggle** 注销全部快捷键。
4. 如果应用移动，AppToggle 会按 Bundle ID 查找相同应用；找不到时点击名称或警告图标，再用详情中的 **重新选择应用…**，保留规则和按键。注册失败可在详情中 **重试注册**。相同 Bundle ID 的安装副本共用一个规则。从 Raycast 迁移时先退出或解除对应快捷键；AppToggle 不替你改绑定。注册成功不保证其他程序没有监听，详情可查看状态与错误。
   快捷键框内的 **X** 只清除该规则组合，真实注销并保存为空，应用、规则 ID 和启用状态保留。绑定/清除失败时保留仍有效的旧绑定，并以全窗单例轻提示说明原因，约 3 秒消失；不把一次修改失败冒充当前注册失败。关闭设置或取消会清理轻提示。
5. **登录时启动**使用原生复选框，仅在 SMAppService 实际启用时勾选；不主动注册或假定成功。待批准或失败时显示简短状态及 **系统设置…**，待批准请求也可 **撤销**；失败详情在 help 中。
6. 辅助功能已有效时仅显示绿色勾号，提供已授权的无障碍 label/help；未有效时显示 **授权…**，只打开系统设置的 **隐私与安全性 → 辅助功能** 页面，不调用额外系统 prompt、不改开关。返回与触发会重新检查实际权限，不能把点击授权入口当成已授权。此前已允许但当前检测无效时查看当前系统状态，不反复删除记录，也不把它解释为你从未授权。窗口查询失败仍显示错误，不猜测 hide/reopen。
   右下帮助图标悬停即显示圆角箭头气泡，按无序列表逐项说明，长条目换行保持项目缩进；向左上展开，移开鼠标或关闭设置即隐藏，不需要点击，也不影响录制或快捷键。

## 边界

- 窗口判定使用公开 Accessibility 元数据，不读内容。运行中目标在有效 AX 许可边界内使用公开 Process Manager 前台请求；不向已有正常窗口发送 reopen、不新建窗口。必要 AX 属性缺失或请求失败仍显示真实错误，不能承诺所有应用都支持。全屏、跨 Space、Stage Manager 遵循系统策略，不改设置或强行移动窗口。
- 激活接口隔离在极小静态 C 桥中，当前 SDK 仍公开提供，但已弃用；最低部署 macOS 13，未来系统兼容性仍需实测。非零 Process Manager 状态与 AX 错误分别保留，不静默回退、重复请求或延长操作时限。
- 系统拦截或用其他技术独占的按键可能根本无法到达录制窗口；不会保存这种未收到的组合。不会枚举第三方监听、修改 Raycast 或改动系统设置。
- 内测分发包包含 ARM64 与 Intel x86_64，最低部署 macOS 13；本地开发证书签名不等于 Developer ID 签名或公证，不承诺免除首次 Gatekeeper 提示。安装到固定路径 `/Applications/AppToggle.app`，初始辅助功能授权由用户完成；不要通过清除隔离属性、TCC 或更换身份规避安全检查。Intel 与其他 Mac 的首次打开和授权流程尚未实机验证。

## 跨设备内测安装

1. 仅运行本次明确受信任来源的内测包 `AppToggle-1.0.1-build9-internal-test.zip`，包含本项目 MIT 许可证和原第三方许可通知；设置窗口采用系统默认定位，保留默认留空的设置页快捷键、启动辅助功能引导与选定的浅色底 **磁吸双片** 图标。解压后保持目录内 `AppToggle.app` 与 `install.command` 相邻；可以放在含空格或中文的目录，不要直接从 ZIP 内运行。接收方不需要源码、Swift、下载依赖、账号、签名私钥或重新签名。已确认的历史 AppToggle 分发包与解压产物在新包校验成功后清理，`dist/` 仅保留最新版包及安装目录。
2. 先从菜单栏退出正在运行的 AppToggle，再双击 `install.command` 在终端运行；也可用终端执行 `"/解压目录/install.command"`。只有 `/Applications/AppToggle.app` 会被安装或升级。需要管理员权限时使用系统 `sudo` 提示，脚本不读取或保存密码。若系统阻止打开脚本，不要清除隔离属性或关闭安全检查；按系统提示为这个受信任文件手动允许打开。
3. 先尝试打开 AppToggle；若被 Gatekeeper 拦截，在尝试打开后一小时内，前往 **系统设置 → 隐私与安全性 → 安全性 → 打开/仍要打开**，由你在系统界面输入登录密码以允许，再次启动。参见 [Apple 官方说明](https://support.apple.com/en-cn/guide/mac-help/mh40616/mac)。启动后如实际辅助功能权限未生效，会显示 **AppToggle 需要辅助功能权限**，说明运行中应用窗口切换需要权限，提供 **去授权**、**稍后**；选择去授权后请自行在 **系统设置 → 隐私与安全性 → 辅助功能** 中启用 AppToggle，如果列表中没有它，点击 **+** 并选择 `/Applications/AppToggle.app` 再开启开关，参见 [Apple 辅助功能说明](https://support.apple.com/guide/mac-help/allow-accessibility-apps-to-access-your-mac-mh43185/mac)。稍后也不影响配置、录制或冷启动。安装器不读取或保存密码、不清除 `com.apple.quarantine`，不改 Gatekeeper、钥匙串、TCC 或辅助功能开关，不安装证书；不承诺其他 Mac 无首次安全提示。

脚本区分 **安装已完成并校验签名**、**已请求打开** 与仍待用户完成的系统允许/授权；`open` 接受请求不证明窗口已打开。升级会检查源、暂存副本和最终安装的 Bundle ID、可执行包与全部架构严格签名，要求 identifier `local.apptoggle.mac` 和 leaf SHA-1 `0E9152B441DA60DA0CD4CA7DC515436CCAFDCCDD`；不依赖开发路径标记。已有目标是符号链接、身份/签名不匹配或 AppToggle 正在运行时拒绝操作，不删除其他应用、不强杀。复制失败时旧安装不变；替换或最终验证失败时尝试恢复旧安装，不能恢复时保留恢复目录并明确报告，不把失败当安装成功。用户偏好与规则不随包分发，也不会由安装器改动。

`"/解压目录/install.command" --check` 只读检查当前系统、源包、目标身份/签名和运行状态，不安装、不启动；通过不代表实际安装或跨机授权已测试。`--help` 显示说明。安装脚本没有网络下载或遥测。请保留 App 内本项目 `LICENSE` 和原 `THIRD-PARTY-LICENSES.txt` 许可通知与资源。

## 构建与验证

需要 Swift 6.2+ 工具链和 macOS SDK；不要求完整 Xcode。可用现有 CLT。本项目内置固定 KeyboardShortcuts 3.1.0 源码（含 CLT 宏兼容调整），构建无需下载依赖；AppToggle 运行不联网。
纯源码编译不需要证书。开发打包安装使用本机已有的代码签名身份：先查看可用证书，再把选定证书的40位SHA-1写入本机 `signing-identity.txt`。该文件不提交，私钥始终留在钥匙串。签名验证同时约束 Bundle ID 与证书 leaf，缺少身份时停止，不使用 ad-hoc 回退；旧 `scripts/install-app.sh` 是仅用于本机源码的开发安装器，依赖本项目来源标记，不能给接收方使用。

```sh
swift build -c release --product AppToggle
security find-identity -v -p codesigning
# 配置本机 signing-identity.txt 后再打包安装
scripts/install-app.sh
open /Applications/AppToggle.app
```

生成跨设备内测包使用独立命令，不安装、不启动、不覆盖本机 `/Applications/AppToggle.app` 或原有 `dist/AppToggle.app`：

```sh
scripts/build-distribution.sh
# 输出 dist/AppToggle-1.0.1-build9-internal-test/{AppToggle.app,install.command}
# 以及 dist/AppToggle-1.0.1-build9-internal-test.zip
```

此命令固定使用现有 `WindowBookmarks Local Development` 证书 `0E9152B441DA60DA0CD4CA7DC515436CCAFDCCDD`，分别编译 macOS 13 的 ARM64 与 x86_64，合成 universal、移除调试符号、使用非个人发行标记并重新签名。任一架构编译或证书失败就停止，不静默生成单架构/ad-hoc 包，不创建证书或更改信任。分发副本仅包含应用可执行文件、元数据、依赖资源与许可；不带来源路径标记、个人规则、原始日志/截图、私钥或源码目录。已有同名内测产物不会被覆盖，重新打包前应先保留并移走旧产物。

生成所必需的检查为定向编译、shell 语法、`plutil` 元数据、`lipo` 架构、`vtool` 两架构的 macOS 13 部署目标、`codesign --verify --deep --strict --all-architectures` 的预期 identifier/leaf，以及 ZIP CRC、解压布局、脚本可执行权限和解压副本签名。没有 Intel/其他 Mac 实机验证；这些静态与包检查不等于首次启动、辅助功能授权或安装行为测试。

应用图标采用选定的 **磁吸双片**：温润浅色圆角方形底、两个错位蓝/靛实体片，保留透明边缘，不画窗口边框或箭头；菜单栏原有单色图标不变。原生 `Resources/AppToggle.icns` 随 App 打包，1024px 源图为 `Resources/AppToggle-1024.png`，256px 预览为 `Resources/AppToggle-preview-256.png`。唯一生产绘制源为 `scripts/DrawAppIcon.swift`，运行 `scripts/build-icons.sh` 使用系统 AppKit 与 `iconutil` 重新生成，不依赖候选临时目录、不下载依赖或使用外部品牌素材。

本地日志仅使用系统统一日志，不上传。按自身 subsystem 查看近期操作关联 ID、事件投递、系统启动 completion、失败 domain/code 与门闩释放：

```sh
/usr/bin/log show --last 10m --style compact --info --debug --predicate 'subsystem == "local.apptoggle.mac"'
```

用户应用路径、具体快捷键与错误细节为 private，不记录窗口标题、内容、普通全局按键、token 或完整偏好。日志中的请求/completion 与实际观察完成分开；绿色注册图标不证明按键已投递或目标已聚焦。

依赖版本、上游 commit 与本地调整见 `Vendor/KeyboardShortcuts/VENDORED.md`；第三方许可见 `THIRD-PARTY-LICENSES.txt`，构建产物内也包含许可。本地 `Evidence/` 可能包含应用映射、日志及截图，不属于发布内容，不应提交。构建产物同样不属于源码发布内容。

## 许可范围

AppToggle 自有代码、脚本及正式图标资源采用 [MIT License](LICENSE)，版权声明为 `Copyright (c) 2026 NicoKam`。分发 App 的 `Contents/Resources/LICENSE` 保留同一完整许可通知。

第三方 KeyboardShortcuts 保留其原作者版权与 MIT 许可证，完整通知见 [THIRD-PARTY-LICENSES.txt](THIRD-PARTY-LICENSES.txt)，上游版本、来源及本地修改见 `Vendor/KeyboardShortcuts/VENDORED.md`；本项目的 MIT 声明不覆盖或替代第三方版权与通知。

选择 MIT 不代表已确认任意第三方资料归属或完成公司开源审批。
