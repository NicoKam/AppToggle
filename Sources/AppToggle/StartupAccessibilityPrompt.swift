import AppKit
import ApplicationServices

@MainActor final class StartupAccessibilityPrompt {
    private var evaluated = false

    func presentIfNeeded() -> NSApplication.ModalResponse? {
        guard !evaluated else { return nil }
        evaluated = true
        guard !AXIsProcessTrusted() else { return nil }

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "AppToggle 需要辅助功能权限"
        alert.informativeText = "AppToggle 需要辅助功能权限来切换已运行应用的窗口。\n请在系统设置 → 隐私与安全性 → 辅助功能中启用 AppToggle。若列表中没有 AppToggle，点击“+”并选择 /Applications/AppToggle.app。\n也可以稍后授权；配置、快捷键录制和启动未运行应用无需此权限。"
        alert.addButton(withTitle: "去授权")
        alert.addButton(withTitle: "稍后").keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}
