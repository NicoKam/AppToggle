import Combine
import Foundation

public enum RuleNoticeKind: Equatable { case information, bindingFailure }

public struct RuleNotice: Identifiable {
    public let id = UUID()
    public let message: String
    public let focus: UUID?
    public let kind: RuleNoticeKind
}

public enum RuleActivity: Equatable {
    case disabled, needsShortcut, registrationFailed, registered, received, inProgress
}

@MainActor public final class RuleEngine: ObservableObject {
    private enum IssueKind: Hashable { case target, registration, edit, operation }
    private struct Flight {
        let generation: UUID
        let operation: Task<Void, Never>
        let timeout: DispatchWorkItem
        let started: ContinuousClock.Instant
    }

    @Published public private(set) var rules: [AppRule] = []
    public let settingsShortcutID = UUID()
    @Published public private(set) var settingsShortcut: KeyChord?
    @Published public private(set) var recording: UUID?
    @Published public private(set) var notice: RuleNotice?
    @Published public private(set) var storageIssue: String? { didSet { refreshProblems() } }
    @Published public private(set) var hasProblems = false
    @Published private var issues: [UUID: [IssueKind: String]] = [:]
    @Published private var registrations: [UUID: UInt32] = [:]
    @Published private var received: Set<UUID> = []
    @Published private var busy: Set<UUID> = []

    private let store: any RulePersistence
    private let resolver: any TargetResolver
    private let registry: any HotKeyRegistry
    private let driver: any ToggleDriver
    private let ownBundleID: String
    private let onOpenSettings: @MainActor () -> Void
    private let timeout: TimeInterval
    private let noticeScheduler: any RuleNoticeScheduler
    private var cancelNotice: (@MainActor () -> Void)?
    private var flights: [UUID: Flight] = [:]
    private var held: Set<UInt32> = []
    private var reportedRepeats: Set<UInt32> = []
    private var loaded = false
    private var canWrite = true
    private var settingsShortcutLoaded = false
    private var canWriteSettingsShortcut = true
    private var started = false

    public init(store: any RulePersistence, resolver: any TargetResolver, registry: any HotKeyRegistry,
                driver: any ToggleDriver, ownBundleID: String, onOpenSettings: @escaping @MainActor () -> Void,
                timeout: Duration = .seconds(6),
                noticeScheduler: any RuleNoticeScheduler = MainQueueNoticeScheduler()) {
        self.store = store
        self.resolver = resolver
        self.registry = registry
        self.driver = driver
        self.ownBundleID = ownBundleID
        self.onOpenSettings = onOpenSettings
        self.noticeScheduler = noticeScheduler
        let components = timeout.components
        self.timeout = Double(components.seconds) + Double(components.attoseconds) / 1e18
    }

    public func start() {
        guard !started else { return }
        started = true
        AppLog.lifecycle.notice("engine.start")
        if !loaded {
            loaded = true
            do { rules = try store.load() }
            catch {
                canWrite = false
                canWriteSettingsShortcut = false
                storageIssue = "无法读取已保存规则；为保护原数据，暂不写入：\(error.localizedDescription)"
                return
            }
        }
        var repaired = false
        for index in rules.indices {
            if let target = resolve(rules[index]), target.url.path != rules[index].path || target.name != rules[index].name {
                rules[index].updateTarget(target)
                repaired = true
            }
            let rule = rules[index]
            guard rule.enabled, let chord = rule.chord else { continue }
            do { registrations[rule.id] = try register(chord, id: rule.id) }
            catch { setIssue(.registration, rule.id, error.localizedDescription) }
        }
        if repaired { save() }
        // Existing application rules get registration priority when stored data conflicts.
        if !settingsShortcutLoaded {
            settingsShortcutLoaded = true
            do { settingsShortcut = try store.loadSettingsShortcut() }
            catch {
                canWriteSettingsShortcut = false
                setIssue(.edit, settingsShortcutID, "无法读取设置快捷键；为保护原数据，暂不写入：\(error.localizedDescription)")
            }
        }
        if let chord = settingsShortcut {
            do { registrations[settingsShortcutID] = try register(chord, id: settingsShortcutID) }
            catch { setIssue(.registration, settingsShortcutID, error.localizedDescription) }
        }
    }

    public func stop() {
        started = false
        AppLog.lifecycle.notice("engine.stop")
        cancelRecording()
        for id in flights.keys { cancelFlight(id) }
        for token in registrations.values {
            // Process exit also releases registrations, even if the OS rejects this cleanup.
            try? registry.unregister(token)
        }
        registrations.removeAll()
        held.removeAll()
        reportedRepeats.removeAll()
        received.removeAll()
        busy.removeAll()
    }

    public var settingsShortcutActivity: RuleActivity {
        guard settingsShortcut != nil else { return .needsShortcut }
        guard registrations[settingsShortcutID] != nil else { return .registrationFailed }
        return received.contains(settingsShortcutID) ? .received : .registered
    }

    public func activity(for rule: AppRule) -> RuleActivity {
        if !rule.enabled { return .disabled }
        if registrations[rule.id] == nil && issues[rule.id]?[.registration] != nil { return .registrationFailed }
        if rule.chord == nil { return .needsShortcut }
        if busy.contains(rule.id) { return .inProgress }
        if registrations[rule.id] == nil { return .registrationFailed }
        return received.contains(rule.id) ? .received : .registered
    }

    public func details(for id: UUID) -> [String] {
        [.target, .registration, .edit, .operation].compactMap { issues[id]?[$0] }
    }

    public func needsReplacement(_ id: UUID) -> Bool { issues[id]?[.target] != nil }

    @discardableResult public func select(_ url: URL, replacing id: UUID? = nil) -> UUID? {
        guard canWrite else { return nil }
        guard let target = resolver.inspect(url) else {
            show("请选择可执行的 macOS .app；普通文件和目录不受支持。", focus: id)
            return nil
        }
        guard !sameID(target.bundleID, ownBundleID) else {
            show("AppToggle 不能绑定自身。", focus: id)
            return nil
        }
        if let existing = rules.first(where: { $0.id != id && sameID($0.bundleID, target.bundleID) }) {
            show("\(existing.name) 已配置；不同安装副本也使用同一条规则。", focus: existing.id)
            return nil
        }
        if let id {
            guard let index = index(of: id) else { return nil }
            cancelFlight(id)
            rules[index].updateTarget(target)
            setIssue(.target, id, nil)
            setIssue(.operation, id, nil)
            save()
            show("已重新选择 \(target.name)，原快捷键仍保留。", focus: id)
            return id
        }
        let rule = AppRule(target: target)
        rules.append(rule)
        save()
        show("已添加 \(target.name)。", focus: rule.id)
        return rule.id
    }

    public func beginRecording(_ id: UUID) {
        if id == settingsShortcutID {
            guard canWriteSettingsShortcut else { return }
        } else {
            guard canWrite, index(of: id) != nil else { return }
        }
        recording = id
    }

    public func cancelRecording() {
        if recording != nil { recording = nil }
        clearNotice()
    }

    public func submitRecording(_ chord: KeyChord) {
        guard let id = recording else { return }
        if id == settingsShortcutID {
            recording = nil
            bindSettingsShortcut(chord)
            return
        }
        guard let index = index(of: id) else { return }
        recording = nil
        let rule = rules[index]
        if rule.chord == chord, registrations[id] != nil || !rule.enabled { clearNotice(); return }
        do {
            let token = try register(chord, id: id)
            do {
                if rule.enabled {
                    try removeRegistration(id)
                    registrations[id] = token
                } else {
                    try registry.unregister(token)
                }
            } catch {
                try? registry.unregister(token)
                throw error
            }
            rules[index].chord = chord
            setIssue(.edit, id, nil)
            setIssue(.registration, id, nil)
            save()
            clearNotice()
            AppLog.rules.notice("binding.changed rule=\(id.uuidString, privacy: .public)")
        } catch {
            if rule.enabled, registrations[id] == nil {
                setIssue(.registration, id, error.localizedDescription)
            }
            showBindingFailure(error.localizedDescription, id: id)
            AppLog.rules.error("binding.rejected rule=\(id.uuidString, privacy: .public) retained=\(self.registrations[id] != nil) reason=\(error.localizedDescription, privacy: .private)")
        }
    }

    public func rejectRecording(_ reason: String) {
        guard let id = recording else { return }
        showBindingFailure(reason, id: id)
    }

    public func clearShortcut(_ id: UUID) {
        if id == settingsShortcutID { clearSettingsShortcut(); return }
        guard canWrite, let index = index(of: id), let chord = rules[index].chord else { return }
        if recording == id { cancelRecording() }
        do { try removeRegistration(id) }
        catch {
            showBindingFailure(error.localizedDescription, id: id, action: "无法清除快捷键")
            AppLog.rules.error("binding.clear-rejected rule=\(id.uuidString, privacy: .public) reason=\(error.localizedDescription, privacy: .private)")
            return
        }
        var updated = rules
        updated[index].chord = nil
        do { try store.save(updated) }
        catch {
            if rules[index].enabled {
                do { registrations[id] = try register(chord, id: id) }
                catch { setIssue(.registration, id, "保存失败后恢复注册也失败：\(error.localizedDescription)") }
            }
            storageIssue = "清除未保存：\(error.localizedDescription)"
            showBindingFailure(error.localizedDescription, id: id, action: "无法清除快捷键")
            return
        }
        rules = updated
        cancelFlight(id)
        setIssue(.registration, id, nil)
        setIssue(.edit, id, nil)
        setIssue(.operation, id, nil)
        storageIssue = nil
        clearNotice()
        AppLog.rules.notice("binding.cleared rule=\(id.uuidString, privacy: .public)")
    }

    public func retrySettingsShortcut() {
        if let chord = settingsShortcut { bindSettingsShortcut(chord) }
    }

    private func bindSettingsShortcut(_ chord: KeyChord) {
        guard canWriteSettingsShortcut else { return }
        let id = settingsShortcutID
        if settingsShortcut == chord, registrations[id] != nil { clearNotice(); return }
        do {
            let token = try register(chord, id: id)
            do { try removeRegistration(id) }
            catch { try? registry.unregister(token); throw error }
            registrations[id] = token
            settingsShortcut = chord
            setIssue(.edit, id, nil)
            setIssue(.registration, id, nil)
            do { try store.saveSettingsShortcut(chord) }
            catch {
                let message = "设置快捷键已在本次会话生效，但未保存：\(error.localizedDescription)"
                setIssue(.edit, id, message)
                show(message, focus: id, kind: .bindingFailure)
                return
            }
            clearNotice()
        } catch {
            if registrations[id] == nil { setIssue(.registration, id, error.localizedDescription) }
            showBindingFailure(error.localizedDescription, id: id)
        }
    }

    private func clearSettingsShortcut() {
        guard canWriteSettingsShortcut, let chord = settingsShortcut else { return }
        let id = settingsShortcutID
        if recording == id { cancelRecording() }
        do { try removeRegistration(id) }
        catch { showBindingFailure(error.localizedDescription, id: id, action: "无法清除快捷键"); return }
        do { try store.saveSettingsShortcut(nil) }
        catch {
            do { registrations[id] = try register(chord, id: id) }
            catch { setIssue(.registration, id, "保存失败后恢复注册也失败：\(error.localizedDescription)") }
            setIssue(.edit, id, "清除未保存")
            showBindingFailure(error.localizedDescription, id: id, action: "无法清除快捷键")
            return
        }
        settingsShortcut = nil
        issues[id] = nil
        refreshProblems()
        clearNotice()
    }

    public func setEnabled(_ enabled: Bool, id: UUID) {
        guard canWrite, let index = index(of: id) else { return }
        let rule = rules[index]
        if !enabled, !rule.enabled { return }
        if enabled, rule.enabled, rule.chord == nil || registrations[id] != nil { return }
        do {
            if enabled, let chord = rule.chord { registrations[id] = try register(chord, id: id) }
            if !enabled {
                try removeRegistration(id)
                cancelFlight(id)
            }
            rules[index].enabled = enabled
            setIssue(.registration, id, nil)
            setIssue(.edit, id, nil)
            setIssue(.operation, id, nil)
            save()
        } catch {
            if registrations[id] == nil {
                setIssue(.registration, id, "\(enabled ? "未能启用" : "未能停用")：\(error.localizedDescription)")
            }
            showBindingFailure(error.localizedDescription, id: id, action: enabled ? "无法启用快捷键" : "无法停用快捷键")
        }
    }

    public func delete(_ id: UUID) {
        guard canWrite, let index = index(of: id) else { return }
        do { try removeRegistration(id) }
        catch {
            setIssue(.edit, id, "未能删除：\(error.localizedDescription)")
            return
        }
        if recording == id { cancelRecording() }
        cancelFlight(id)
        issues[id] = nil
        refreshProblems()
        if notice?.focus == id { clearNotice() }
        rules.remove(at: index)
        save()
    }

    public func hotKey(_ event: HotKeyEvent, token: UInt32, id: UUID) {
        guard started, registrations[id] == token else {
            AppLog.shortcuts.debug("event.ignored rule=\(id.uuidString, privacy: .public) reason=stale-or-stopped")
            return
        }
        switch event {
        case .released:
            AppLog.shortcuts.notice("event.released rule=\(id.uuidString, privacy: .public) held=\(self.held.contains(token)) in-flight=\(self.flights[id] != nil)")
            held.remove(token)
            reportedRepeats.remove(token)
        case .pressed:
            // Carbon can deliver repeats; keeping press state separate from in-flight state
            // prevents a completed action from hiding the target on the same physical press.
            guard held.insert(token).inserted else {
                if reportedRepeats.insert(token).inserted {
                    AppLog.shortcuts.notice("event.ignored rule=\(id.uuidString, privacy: .public) reason=held-repeat in-flight=\(self.flights[id] != nil)")
                }
                return
            }
            let ruleIndex = index(of: id)
            guard id == settingsShortcutID || ruleIndex != nil else { return }
            AppLog.shortcuts.notice("event.received rule=\(id.uuidString, privacy: .public)")
            if recording != nil {
                AppLog.shortcuts.debug("event.recording rule=\(id.uuidString, privacy: .public)")
                let chord = id == settingsShortcutID ? settingsShortcut : ruleIndex.flatMap { rules[$0].chord }
                if let chord { submitRecording(chord) }
                return
            }
            if !received.contains(id) { received.insert(id) }
            if id == settingsShortcutID { onOpenSettings(); return }
            guard let index = ruleIndex else { return }
            guard flights[id] == nil else {
                AppLog.shortcuts.notice("event.ignored rule=\(id.uuidString, privacy: .public) reason=in-flight")
                return
            }
            guard let target = resolve(rules[index]) else { return }
            if target.url.path != rules[index].path || target.name != rules[index].name {
                rules[index].updateTarget(target)
                save()
            }
            toggle(target, id: id)
        }
    }

    private func toggle(_ target: AppTarget, id: UUID) {
        setIssue(.operation, id, nil)
        let generation = UUID()
        let started = ContinuousClock().now
        AppLog.toggle.notice("operation.start rule=\(id.uuidString, privacy: .public) op=\(generation.uuidString, privacy: .public)")
        let action = driver.prepare(target, operationID: generation)
        let operation = Task { [weak self] in
            do {
                try Task.checkCancellation()
                try await action()
                self?.finish(id, generation: generation, failure: nil)
            } catch {
                self?.finish(id, generation: generation, failure: error.localizedDescription)
            }
        }
        // A cancellable main-queue deadline avoids the Swift 6.3 CLT/installed-runtime
        // Task.sleep deallocation failure observed in the packaged GUI process.
        let deadline = DispatchWorkItem { [weak self] in
            self?.finish(id, generation: generation, failure: "未在时限内观察到切换完成，可以再按一次。", cancel: true)
        }
        flights[id] = Flight(generation: generation, operation: operation, timeout: deadline, started: started)
        busy.insert(id)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: deadline)
    }

    private func finish(_ id: UUID, generation: UUID, failure: String?, cancel: Bool = false) {
        guard let flight = flights[id], flight.generation == generation else { return }
        flights[id] = nil
        flight.timeout.cancel()
        if cancel { flight.operation.cancel() }
        busy.remove(id)
        let elapsed = flight.started.duration(to: ContinuousClock().now).components
        let milliseconds = Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15
        if let failure {
            let failureCode = cancel ? "deadline" : "action-error"
            AppLog.toggle.error("operation.failed rule=\(id.uuidString, privacy: .public) op=\(generation.uuidString, privacy: .public) timeout=\(cancel) cause=\(failureCode, privacy: .public) ms=\(milliseconds) detail=\(failure, privacy: .private)")
        } else {
            AppLog.toggle.notice("operation.observed rule=\(id.uuidString, privacy: .public) op=\(generation.uuidString, privacy: .public) ms=\(milliseconds)")
        }
        AppLog.toggle.debug("flight.released rule=\(id.uuidString, privacy: .public) op=\(generation.uuidString, privacy: .public)")
        setIssue(.operation, id, failure.map { "上次切换失败：\($0)" })
    }

    private func cancelFlight(_ id: UUID) {
        guard let flight = flights.removeValue(forKey: id) else { return }
        flight.operation.cancel()
        flight.timeout.cancel()
        busy.remove(id)
        AppLog.toggle.debug("flight.cancelled rule=\(id.uuidString, privacy: .public) op=\(flight.generation.uuidString, privacy: .public)")
    }

    private func register(_ chord: KeyChord, id: UUID) throws -> UInt32 {
        if let conflict = rules.first(where: { $0.id != id && $0.chord == chord }) {
            throw RuleConflict(name: conflict.name)
        }
        if id != settingsShortcutID, settingsShortcut == chord {
            throw RuleConflict(name: "打开 AppToggle 设置")
        }
        return try registry.register(chord, for: id)
    }

    private func removeRegistration(_ id: UUID) throws {
        guard let token = registrations[id] else { return }
        try registry.unregister(token)
        registrations[id] = nil
        held.remove(token)
        if received.contains(id) { received.remove(id) }
        reportedRepeats.remove(token)
    }

    private func resolve(_ rule: AppRule) -> AppTarget? {
        let original = URL(fileURLWithPath: rule.path)
        let target: AppTarget?
        if let local = resolver.inspect(original), sameID(local.bundleID, rule.bundleID) {
            target = local
        } else if let url = resolver.locate(rule.bundleID), url != original,
                  let located = resolver.inspect(url), sameID(located.bundleID, rule.bundleID) {
            target = located
        } else {
            target = nil
        }
        setIssue(.target, rule.id, target == nil ? "找不到匹配的应用，请重新选择 .app。" : nil)
        AppLog.rules.debug("target.resolved rule=\(rule.id.uuidString, privacy: .public) success=\(target != nil) path=\(target?.url.path ?? rule.path, privacy: .private)")
        return target
    }

    private func save() {
        guard canWrite else { return }
        do {
            try store.save(rules)
            if storageIssue != nil { storageIssue = nil }
        } catch {
            storageIssue = "规则已在本次会话生效，但未保存：\(error.localizedDescription)"
        }
    }

    private func setIssue(_ kind: IssueKind, _ id: UUID, _ message: String?) {
        guard issues[id]?[kind] != message else { return }
        if let message { issues[id, default: [:]][kind] = message }
        else {
            issues[id]?[kind] = nil
            if issues[id]?.isEmpty == true { issues[id] = nil }
        }
        refreshProblems()
    }

    private func refreshProblems() {
        let problem = storageIssue != nil || !issues.isEmpty
        if hasProblems != problem { hasProblems = problem }
    }

    private func index(of id: UUID) -> Int? { rules.firstIndex { $0.id == id } }
    private func sameID(_ first: String, _ second: String) -> Bool { first.caseInsensitiveCompare(second) == .orderedSame }
    public func clearNotice() {
        cancelNotice?()
        cancelNotice = nil
        if notice != nil { notice = nil }
    }

    private func showBindingFailure(_ reason: String, id: UUID, action: String = "无法绑定") {
        let retained = registrations[id] != nil ? "，已保留原快捷键" : ""
        show("\(action)\(retained)：\(reason)", focus: id, kind: .bindingFailure)
    }

    private func show(_ message: String, focus: UUID?, kind: RuleNoticeKind = .information) {
        cancelNotice?()
        let next = RuleNotice(message: message, focus: focus, kind: kind)
        notice = next
        cancelNotice = noticeScheduler.schedule(after: 3) { [weak self] in
            guard self?.notice?.id == next.id else { return }
            self?.clearNotice()
        }
    }
}

private struct RuleConflict: LocalizedError {
    let name: String
    var errorDescription: String? { "该组合已分配给 \(name)（也检查已停用规则）。" }
}

@MainActor public final class LoginSettings: ObservableObject {
    @Published public private(set) var status: LoginStatus = .unknown
    @Published public private(set) var issue: String?
    private let service: any LoginService

    public init(service: any LoginService) {
        self.service = service
        refresh()
    }

    public func refresh() { status = service.status }

    public func setEnabled(_ enabled: Bool) {
        issue = nil
        do {
            if enabled { try service.enable() }
            else { try service.disable() }
        } catch {
            issue = "系统未接受请求：\(error.localizedDescription)"
        }
        refresh()
    }
}
