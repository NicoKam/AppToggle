import AppKit
import AppToggleCore
import ApplicationServices

@MainActor struct SystemWindowAccess: WindowAccessService {
    var isTrusted: Bool { AXIsProcessTrusted() }

    func openSettings() throws {
        guard !isTrusted else { return }
        let destination = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        let opened = NSWorkspace.shared.open(destination)
        AppLog.access.notice("settings.open-request accepted=\(opened)")
        guard opened else {
            throw NSError(domain: "AppToggle.SystemSettings", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "系统未接受辅助功能设置页面打开请求。"])
        }
    }
}
