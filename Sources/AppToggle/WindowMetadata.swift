import AppKit
import AppToggleCore
import ApplicationServices
import AppToggleCarbon

// Accessibility metadata only: never reads titles, text, screenshots, or window contents.
@MainActor enum WindowMetadata {
    struct Entry {
        let element: AXUIElement
        let state: AppWindowState
    }

    static func read(_ app: NSRunningApplication) throws -> [Entry] {
        guard AXIsProcessTrusted() else {
            AppLog.access.error("windows.query-denied")
            throw WindowFailure.permission
        }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.4)
        let raw = try attribute(root, kAXWindowsAttribute)
        guard var windows = raw as? [AXUIElement] else { throw WindowFailure.invalidMetadata }
        // AppKit omits off-Space full-screen windows from AXWindows, but still exposes its primary windows.
        for name in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var value: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(root, name as CFString, &value)
            if result == .noValue { continue }
            guard result == .success else { throw WindowFailure.api("读取 \(name)", result.rawValue) }
            guard let value else { continue }
            guard CFGetTypeID(value) == AXUIElementGetTypeID() else { throw WindowFailure.invalidMetadata }
            let window = value as! AXUIElement
            if !windows.contains(where: { CFEqual($0, window) }) { windows.append(window) }
        }
        var entries: [Entry] = []
        for window in windows {
            guard let role = try attribute(window, kAXRoleAttribute) as? String else { throw WindowFailure.invalidMetadata }
            // Finder advertises its desktop AXScrollArea in AXWindows. It is not a normal window.
            guard role == kAXWindowRole else { continue }
            guard let subrole = try attribute(window, kAXSubroleAttribute) as? String else { throw WindowFailure.invalidMetadata }
            guard [kAXStandardWindowSubrole, kAXDialogSubrole, kAXSystemDialogSubrole].contains(subrole) else { continue }
            guard let minimized = try attribute(window, kAXMinimizedAttribute) as? Bool,
                  let fullScreen = try attribute(window, "AXFullScreen") as? Bool else { throw WindowFailure.invalidMetadata }
            entries.append(Entry(element: window, state: .init(minimized: minimized, fullScreen: fullScreen)))
        }
        return entries
    }

    static func activate(_ app: NSRunningApplication, operationID: UUID) throws {
        guard AXIsProcessTrusted() else { throw WindowFailure.permission }
        let result = AppToggleActivateProcess(app.processIdentifier)
        AppLog.toggle.notice("action.front-process op=\(operationID.uuidString, privacy: .public) target-pid=\(app.processIdentifier) result=\(result)")
        guard result == 0 else { throw WindowFailure.activation(result) }
    }

    static func restore(_ windows: [Entry]) throws {
        for window in windows where window.state.minimized {
            let result = AXUIElementSetAttributeValue(window.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            guard result == .success else { throw WindowFailure.api("恢复窗口", result.rawValue) }
        }
    }

    private static func attribute(_ node: AXUIElement, _ name: String) throws -> CFTypeRef? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(node, name as CFString, &value)
        if result != .success { AppLog.access.error("windows.query-error attribute=\(name, privacy: .public) code=\(result.rawValue)") }
        guard result == .success else { throw WindowFailure.api("读取 \(name)", result.rawValue) }
        return value
    }
}

enum WindowFailure: LocalizedError {
    case permission, invalidMetadata, api(String, Int32), activation(Int32)
    var errorDescription: String? {
        switch self {
        case .permission: return "当前安装版没有有效辅助功能许可，请查看当前系统状态。不猜测窗口状态，无需输入监控或录屏。"
        case .invalidMetadata: return "目标应用未提供完整的公开窗口状态，不能可靠切换。"
        case .api(let operation, let code): return "\(operation)失败（AXError \(code)）；未猜测窗口状态，请重试或检查目标应用支持。"
        case .activation(let code): return "激活应用失败（Process Manager \(code)）；未猜测窗口状态，请检查目标应用是否仍在运行。"
        }
    }
}

// Observers exist only during a reopen/restore operation. No polling or persistent directory/window scan.
@MainActor final class WindowChangeObservation {
    private final class Signal {
        let continuation: AsyncStream<Void>.Continuation
        var pendingRestorations: [AXUIElement]
        var windowCreated = false
        var windowFocused = false
        init(_ continuation: AsyncStream<Void>.Continuation, windows: [WindowMetadata.Entry]) {
            self.continuation = continuation
            pendingRestorations = windows.filter { $0.state.minimized }.map(\.element)
        }
        func received(_ window: AXUIElement, notification: CFString) {
            if notification as String == kAXWindowDeminiaturizedNotification {
                pendingRestorations.removeAll { CFEqual($0, window) }
            }
            if notification as String == kAXWindowCreatedNotification { windowCreated = true }
            if notification as String == kAXFocusedWindowChangedNotification { windowFocused = true }
            AppLog.toggle.notice("observe.window event=\(notification as String, privacy: .public) pending-restores=\(self.pendingRestorations.count)")
            continuation.yield(())
        }
    }
    private var observer: AXObserver?
    private var registrations: [(AXUIElement, String)] = []
    private let signal: Signal
    var restorationFinished: Bool { signal.pendingRestorations.isEmpty }
    var reopenWindowReady: Bool { signal.windowCreated && signal.windowFocused }

    init(app: NSRunningApplication, windows: [WindowMetadata.Entry], continuation: AsyncStream<Void>.Continuation) {
        signal = Signal(continuation, windows: windows)
        var observer: AXObserver?
        let result = AXObserverCreate(app.processIdentifier, { _, window, notification, context in
            guard let context else { return }
            Unmanaged<Signal>.fromOpaque(context).takeUnretainedValue().received(window, notification: notification)
        }, &observer)
        guard result == .success, let observer else { return }
        self.observer = observer
        let root = AXUIElementCreateApplication(app.processIdentifier)
        let context = Unmanaged.passUnretained(signal).toOpaque()
        func add(_ node: AXUIElement, _ name: String) {
            if AXObserverAddNotification(observer, node, name as CFString, context) == .success {
                registrations.append((node, name))
            }
        }
        add(root, kAXWindowCreatedNotification)
        add(root, kAXFocusedWindowChangedNotification)
        for window in windows {
            add(window.element, kAXWindowDeminiaturizedNotification)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    func close() {
        guard let observer else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        for (node, name) in registrations { AXObserverRemoveNotification(observer, node, name as CFString) }
        registrations.removeAll()
        self.observer = nil
    }
}
