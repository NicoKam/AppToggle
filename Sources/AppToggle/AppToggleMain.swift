import AppKit
import AppToggleCore
import Combine
import SwiftUI
import UniformTypeIdentifiers

@main @MainActor struct AppToggleMain {
    static func main() {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        application.delegate = delegate
        application.run()
        withExtendedLifetime(delegate) {}
    }
}

@MainActor private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let keys = CarbonHotKeys()
    private lazy var engine = RuleEngine(store: DefaultsRules(), resolver: BundleTargets(), registry: keys,
                                         driver: WorkspaceToggle(onAccessRequired: { [weak self] in self?.access.markNeeded() }),
                                         ownBundleID: Bundle.main.bundleIdentifier ?? "local.apptoggle.mac",
                                         onOpenSettings: { [weak self] in self?.showSettings() })
    private lazy var recorder = ShortcutRecorder(engine: engine)
    private lazy var login = LoginSettings(service: SystemLogin())
    private lazy var access = WindowAccessSettings(service: SystemWindowAccess())
    private let startup = StartupGuide()
    private let startupAccessPrompt = StartupAccessibilityPrompt()
    private var startupKind: StartupKind = .manual
    private var statusItem: NSStatusItem?
    private var statusObservation: AnyCancellable?
    private var settingsWindow: NSWindow?
    private var accessRefreshQueued = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        startupKind = NativeStartupContext.current
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMainMenu()
        logStartupIdentity()
        let currentKind = NativeStartupContext.current
        if currentKind != .manual { startupKind = currentKind }
        keys.receive = { [weak self] event, token, id in
            guard let self else { return }
            let wasRecording = engine.recording != nil
            engine.hotKey(event, token: token, id: id)
            if wasRecording { recorder.reconcile() }
        }
        engine.start()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.setAccessibilityTitle("AppToggle")
        item.button?.toolTip = "AppToggle"
        let menu = NSMenu()
        for (title, action) in [("设置…", #selector(showSettings)), ("退出 AppToggle", #selector(quit))] {
            let command = NSMenuItem(title: title, action: action, keyEquivalent: "")
            command.target = self
            menu.addItem(command)
        }
        item.menu = menu
        statusItem = item
        statusObservation = engine.$hasProblems.combineLatest(access.$needsAttention).sink { [weak item] problem, needsAccess in
            item?.length = needsAccess ? NSStatusItem.variableLength : NSStatusItem.squareLength
            item?.button?.title = needsAccess ? "需要辅助功能" : ""
            item?.button?.image = NSImage(systemSymbolName: problem || needsAccess ? "exclamationmark.circle" : "keyboard",
                                         accessibilityDescription: needsAccess ? "AppToggle 需要辅助功能，打开设置授权" : "AppToggle")
            item?.button?.toolTip = needsAccess ? "AppToggle：点击菜单中的设置，开启辅助功能。未自动申请或改变权限。"
                : problem ? "AppToggle：打开设置查看问题" : "AppToggle"
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.access.refresh()
            let offerSettings = self.startup.offer(kind: self.startupKind, isTrusted: self.access.status == .trusted)
            if let response = self.startupAccessPrompt.presentIfNeeded() {
                if response == .alertFirstButtonReturn {
                    self.access.request()
                    if self.access.issue != nil { self.showSettings() }
                } else if offerSettings {
                    self.showSettings()
                }
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        access.refresh()
        startup.offer(kind: .manual, isTrusted: access.status == .trusted)
        showSettings()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        recorder.cancel()
        engine.stop()
        keys.close()
    }

    private func configureMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(title: "AppToggle", action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: "AppToggle")
        let settings = NSMenuItem(title: "设置…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        let hide = NSMenuItem(title: "隐藏 AppToggle", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        hide.target = NSApp
        appMenu.addItem(hide)
        let quitItem = NSMenuItem(title: "退出 AppToggle", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)
        appItem.submenu = appMenu
        main.addItem(appItem)

        let windowItem = NSMenuItem(title: "窗口", action: nil, keyEquivalent: "")
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.mainMenu = main
        NSApp.windowsMenu = windowMenu
    }

    @objc private func quit() { NSApp.terminate(nil) }


    private func setSettingsRole(_ regular: Bool) -> Bool {
        if regular && NSApp.activationPolicy() != .regular && NSApp.isActive {
            NSApp.deactivate()
        }
        let desired: NSApplication.ActivationPolicy = regular ? .regular : .accessory
        let changed = NSApp.setActivationPolicy(desired)
        let actual = NSApp.activationPolicy()
        AppLog.lifecycle.notice("settings.role regular=\(regular) changed=\(changed) policy=\(actual.rawValue)")
        guard actual == desired else {
            NSApp.presentError(NSError(domain: "local.apptoggle.settings", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "系统未将设置窗口切换到请求的显示方式。请关闭后重新打开设置。"]))
            return false
        }
        return true
    }

    @objc private func showSettings() {
        guard setSettingsRole(true) else { return }
        let window: NSWindow
        if let settingsWindow { window = settingsWindow }
        else {
            let controller = NSHostingController(rootView: SettingsView(engine: engine, login: login, access: access,
                select: { [weak self] id in self?.chooseApplication(replacing: id) },
                record: { [weak self] id in self?.recorder.begin(id) },
                cancel: { [weak self] in self?.recorder.cancel() },
                clear: { [weak self] id in
                    self?.engine.clearShortcut(id)
                    self?.recorder.reconcile()
                }))
            // The resizable NSWindow owns its frame, not SwiftUI's ideal content size.
            controller.sizingOptions = []
            window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.title = "AppToggle 设置"
            window.identifier = NSUserInterfaceItemIdentifier("AppToggle.Settings")
            window.contentMinSize = NSSize(width: 520, height: 300)
            window.setContentSize(NSSize(width: 560, height: 390))
            window.delegate = self
            window.setFrameAutosaveName("AppToggle.Settings")
            settingsWindow = window
        }
        login.refresh()
        refreshAccess()
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        AppLog.lifecycle.notice("settings.activate requested-native=true")
    }

    private func chooseApplication(replacing id: UUID?) {
        guard let window = settingsWindow else { return }
        recorder.cancel()
        let panel = NSOpenPanel()
        panel.title = id == nil ? "添加应用" : "重新选择应用"
        panel.prompt = "选择"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.engine.select(url, replacing: id)
        }
    }


    private func refreshAccess() {
        guard !accessRefreshQueued else { return }
        accessRefreshQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.accessRefreshQueued = false
            self.access.refresh()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) { refreshAccess() }
    func windowDidBecomeKey(_ notification: Notification) {
        login.refresh()
        refreshAccess()
    }
    func windowDidResignKey(_ notification: Notification) { recorder.cancel() }

    func windowWillClose(_ notification: Notification) {
        recorder.cancel()
        _ = setSettingsRole(false)
    }
}
