import AppKit
import AppToggleCore
import ServiceManagement

@MainActor struct BundleTargets: TargetResolver {
    func inspect(_ url: URL) -> AppTarget? {
        guard url.isFileURL else { return nil }
        let url = url.standardizedFileURL.resolvingSymlinksInPath()
        guard url.pathExtension.lowercased() == "app",
              (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
              let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, !id.isEmpty,
              let packageType = bundle.object(forInfoDictionaryKey: "CFBundlePackageType") as? String,
              (packageType == "APPL" || packageType == "FNDR"),
              let executable = bundle.executableURL,
              FileManager.default.isExecutableFile(atPath: executable.path) else { return nil }
        let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
        return AppTarget(bundleID: id, url: url, name: name)
    }

    func locate(_ bundleID: String) -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }
}

@MainActor struct WorkspaceToggle: ToggleDriver {
    private let workspace = NSWorkspace.shared
    let onAccessRequired: @MainActor () -> Void

    func prepare(_ target: AppTarget, operationID: UUID) -> ToggleOperation {
        let front = workspace.frontmostApplication
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: target.bundleID)
            .filter { !$0.isTerminated }
        let app = running.first { $0.processIdentifier == front?.processIdentifier }
            ?? running.first { $0.bundleURL?.standardizedFileURL.resolvingSymlinksInPath() == target.url }
            ?? running.first
        AppLog.toggle.notice("plan.process op=\(operationID.uuidString, privacy: .public) running=\(app != nil) launching=\(app?.isFinishedLaunching == false) target=\(target.bundleID, privacy: .private)")
        do {
            if app == nil || app?.isFinishedLaunching == false {
                AppLog.toggle.notice("plan.launch op=\(operationID.uuidString, privacy: .public) ax-query=false")
                return { try await perform(.launch, target: target, app: app, windows: [], operationID: operationID) }
            }
            let windows = try app.map { try WindowMetadata.read($0) } ?? []
            let intent = ToggleIntent(running: app != nil, hidden: app?.isHidden ?? false,
                                      frontmost: app != nil && app?.processIdentifier == front?.processIdentifier,
                                      windows: windows.map(\.state))
            AppLog.toggle.notice("plan.intent op=\(operationID.uuidString, privacy: .public) intent=\(String(describing: intent), privacy: .public)")
            return { try await perform(intent, target: target, app: app, windows: windows, operationID: operationID) }
        } catch {
            AppLog.access.error("plan.failed op=\(operationID.uuidString, privacy: .public) reason=\(error.localizedDescription, privacy: .private)")
            if let failure = error as? WindowFailure, case .permission = failure { onAccessRequired() }
            return { throw error }
        }
    }

    private func perform(_ intent: ToggleIntent, target: AppTarget, app: NSRunningApplication?, windows: [WindowMetadata.Entry], operationID: UUID) async throws {
        AppLog.toggle.notice("action.context op=\(operationID.uuidString, privacy: .public) target-pid=\(app?.processIdentifier ?? -1) caller-active=\(NSApp.isActive) caller-policy=\(NSApp.activationPolicy().rawValue) main-thread=\(Thread.isMainThread) modal=\(NSApp.modalWindow != nil) sheet=\(NSApp.keyWindow?.attachedSheet != nil) modifiers=\(NSEvent.modifierFlags.rawValue)")
        let center = workspace.notificationCenter
        let (events, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let notifications: [Notification.Name] = [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification]
        let observations = notifications.map { name in
            center.addObserver(forName: name, object: nil, queue: nil) { notification in
                guard let changed = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      changed.bundleIdentifier == target.bundleID else { return }
                AppLog.toggle.notice("observe.signal op=\(operationID.uuidString, privacy: .public) event=\(notification.name.rawValue, privacy: .public)")
                signal.yield(())
            }
        }
        let windowObservation = app.flatMap { app in
            intent == .reopen || intent == .restoreMinimized
                ? WindowChangeObservation(app: app, windows: windows, continuation: signal) : nil
        }
        defer {
            windowObservation?.close()
            for observer in observations { center.removeObserver(observer) }
            signal.finish()
        }

        var activationPending = false
        let running: NSRunningApplication
        if let app, intent != .reopen, intent != .launch {
            guard !app.isTerminated else { throw ToggleFailure.terminated }
            running = app
            // The Boolean return is not proof of state: macOS can return false and still hide/unhide.
            switch intent {
            case .hide:
                let accepted = running.hide()
                AppLog.toggle.notice("action.hide-request op=\(operationID.uuidString, privacy: .public) accepted=\(accepted)")
            case .unhideAndActivate:
                activationPending = true
                let accepted = running.unhide()
                AppLog.toggle.notice("action.unhide-request op=\(operationID.uuidString, privacy: .public) accepted=\(accepted)")
            case .activate:
                try WindowMetadata.activate(running, operationID: operationID)
            case .restoreMinimized:
                activationPending = true
                try WindowMetadata.restore(windows)
                if running.isHidden {
                    let accepted = running.unhide()
                    AppLog.toggle.notice("action.unhide-request op=\(operationID.uuidString, privacy: .public) accepted=\(accepted)")
                }
            case .keepVisible: break
            case .launch, .reopen: break
            }
        } else {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            configuration.createsNewApplicationInstance = false
            configuration.promptsUserIfNeeded = false
            AppLog.toggle.notice("launch.request op=\(operationID.uuidString, privacy: .public) path=\(target.url.path, privacy: .private)")
            do {
                running = try await workspace.openApplication(at: target.url, configuration: configuration)
                AppLog.toggle.notice("launch.completion op=\(operationID.uuidString, privacy: .public) pid=\(running.processIdentifier) active=\(running.isActive)")
            } catch {
                let failure = error as NSError
                AppLog.toggle.error("launch.completion-failed op=\(operationID.uuidString, privacy: .public) domain=\(failure.domain, privacy: .public) code=\(failure.code) reason=\(failure.localizedDescription, privacy: .private)")
                throw error
            }
        }

        var previousHidden: Bool?
        var previousFrontPID: pid_t?
        defer {
            AppLog.toggle.notice("observe.final op=\(operationID.uuidString, privacy: .public) target-pid=\(running.processIdentifier) front-pid=\(workspace.frontmostApplication?.processIdentifier ?? -1) hidden=\(running.isHidden) terminated=\(running.isTerminated) intent=\(String(describing: intent), privacy: .public)")
        }
        func observed() throws -> Bool {
            try Task.checkCancellation()
            guard !running.isTerminated else { throw ToggleFailure.terminated }
            let hidden = running.isHidden
            // Unhide and deminiaturization are asynchronous; activate only after their observed completion.
            if activationPending && !hidden &&
                (intent != .restoreMinimized || windowObservation?.restorationFinished == true) {
                activationPending = false
                try WindowMetadata.activate(running, operationID: operationID)
            }
            let frontPID = workspace.frontmostApplication?.processIdentifier ?? -1
            let frontMatches = frontPID == running.processIdentifier
            if previousHidden != hidden || previousFrontPID != frontPID {
                AppLog.toggle.notice("observe.state op=\(operationID.uuidString, privacy: .public) target-pid=\(running.processIdentifier) front-pid=\(frontPID) hidden=\(hidden) front-match=\(frontMatches)")
                previousHidden = hidden
                previousFrontPID = frontPID
            }
            if intent == .hide { return hidden }
            guard !hidden && frontMatches else { return false }
            if intent == .restoreMinimized && windowObservation?.restorationFinished != true { return false }
            if intent == .reopen && windowObservation?.reopenWindowReady != true { return false }
            if intent == .reopen || intent == .restoreMinimized {
                let current = try WindowMetadata.read(running)
                return !current.isEmpty && current.contains { !$0.state.minimized }
            }
            return true
        }
        if try observed() { return }
        for await _ in events { if try observed() { return } }
        try Task.checkCancellation()
    }
}

private enum ToggleFailure: LocalizedError {
    case terminated

    var errorDescription: String? {
        switch self {
        case .terminated: return "目标应用在切换期间已退出，请重试。"
        }
    }
}

@MainActor struct SystemLogin: LoginService {
    private var service: SMAppService { .mainApp }

    var status: LoginStatus {
        switch service.status {
        case .notRegistered: return .disabled
        case .enabled: return .enabled
        case .requiresApproval: return .awaitingApproval
        case .notFound: return .unavailable
        @unknown default: return .unknown
        }
    }

    func enable() throws { try service.register() }
    func disable() throws { try service.unregister() }
}
