# AppToggle

<img src="Resources/AppToggle-preview-256.png" alt="AppToggle icon" width="96" height="96">

**English** · [简体中文](README.zh-CN.md)

A macOS menu bar app that launches, shows, or hides your apps with a single shortcut per app.

## Features

- Global app shortcuts: launch an app, bring it forward, or hide it when already in front.
- Restore windows when all are minimized, or reopen an app with closed windows. Apps with a full-screen window are not hidden.
- An optional global shortcut for AppToggle's settings, plus launch at login.
- Automatically saved local settings. No account, network requests, or telemetry.

Built with Swift, SwiftUI, and AppKit. The app interface is currently in Simplified Chinese.

## Requirements

- macOS 13 or later.
- To build: Swift 6.2+ and a macOS SDK from compatible Xcode Command Line Tools or Xcode; full Xcode is not required.
- To package a runnable `.app`: your own code-signing certificate and its private key in Keychain. Compiling alone does not require a certificate.

## Build and run

There are no downloadable release binaries yet. Build from source:

```sh
git clone https://github.com/NicoKam/AppToggle.git
cd AppToggle
swift build -c release --product AppToggle
```

Dependencies are included in the repository; the build does not download packages.

To create the app bundle, list your signing identities:

```sh
security find-identity -v -p codesigning
```

Copy **your own** identity's 40-character SHA-1, then run these commands and paste it at the prompt:

```sh
printf 'Certificate SHA-1: '
read -r identity
printf '%s\n' "$identity" > signing-identity.txt
scripts/build-app.sh
open dist/AppToggle.app
```

Git ignores `signing-identity.txt`. The script requires the matching certificate and private key; it creates neither and has no unsigned fallback. The bundle targets your Mac's architecture, not both architectures.

Local builds are not notarized. If macOS blocks a build you trust, use its security approval flow; do not disable Gatekeeper or remove quarantine attributes.

## Quick start

1. Open AppToggle's menu bar menu → **设置…** (Settings).
2. Click **添加应用** (Add app), choose an `.app`, and click its shortcut field.
3. Press and release a key with Command, Control, or Option; Shift is optional. Esc cancels recording. Recording does not switch apps.
4. Press that shortcut anywhere to toggle the app. Changes save automatically; closing settings keeps shortcuts active. Quit from the menu bar to stop AppToggle.

**打开设置快捷键** assigns a shortcut for AppToggle's settings, empty by default. It only opens or brings forward that window—never hides it or opens macOS System Settings. **X** clears a binding; each rule's checkbox enables or disables it. **登录时启动** enables launch at login, subject to macOS approval.

### Permissions and limits

AppToggle prompts for Accessibility access on startup if needed. Enable it in **System Settings → Privacy & Security → Accessibility** to toggle running apps and restore windows. Choose **稍后** (Later) to keep configuring, recording shortcuts, opening AppToggle's settings, and launching apps that are not running. Input Monitoring and Screen Recording are not required; AppToggle reads window state, not contents.

Window switching depends on the app's Accessibility metadata and macOS Spaces/Stage Manager behavior. Failed window queries show an error rather than guessing what to hide or reopen.

A green check means the shortcut registered, not that other tools cannot intercept it. Disable matching shortcuts elsewhere; click a rule's name or status for errors, registration retry, or to reselect a moved app.

## Contributing

Issues and pull requests are welcome. Include your macOS version, reproduction steps, and expected behavior; omit sensitive data. For development, use `scripts/build-app.sh debug` with the same signing setup.

## License and credits

AppToggle's code, scripts, and official icon are licensed under [MIT](LICENSE).

[KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus retains its original copyright and MIT license; see [THIRD-PARTY-LICENSES.txt](THIRD-PARTY-LICENSES.txt). AppToggle's license does not replace that notice.
