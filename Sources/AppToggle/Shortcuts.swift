import AppKit
import AppToggleCore
import Carbon.HIToolbox
import KeyboardShortcuts

extension KeyChord {
    private static let ordinaryModifiers = UInt32(cmdKey | optionKey | controlKey | shiftKey)
    private static let primaryModifiers = UInt32(cmdKey | optionKey | controlKey)

    var shortcut: KeyboardShortcuts.Shortcut {
        .init(carbonKeyCode: Int(keyCode), carbonModifiers: Int(modifiers))
    }

    var canRegister: Bool {
        modifiers & Self.primaryModifiers != 0 && modifiers & ~Self.ordinaryModifiers == 0
            && (shortcut.key != nil) && !(54...63).contains(keyCode) && !(72...74).contains(keyCode)
    }

    static func candidate(_ event: NSEvent) -> Self? {
        guard let shortcut = KeyboardShortcuts.Shortcut(event: event) else { return nil }
        let chord = Self(keyCode: event.keyCode, modifiers: UInt32(shortcut.carbonModifiers) & ordinaryModifiers)
        return chord.canRegister ? chord : nil
    }
}

@MainActor final class CarbonHotKeys: HotKeyRegistry {
    private static let signature: UInt32 = 0x41505447 // APTG
    private struct Entry { let id: UUID; let reference: EventHotKeyRef }
    private var entries: [UInt32: Entry] = [:]
    private var lastToken: UInt32 = 0
    private var handler: EventHandlerRef?
    var receive: ((HotKeyEvent, UInt32, UUID) -> Void)?

    func register(_ chord: KeyChord, for id: UUID) throws -> UInt32 {
        guard chord.canRegister else { throw HotKeyFailure.unsupported }
        guard !chord.shortcut.isTakenBySystem else { throw HotKeyFailure.reserved }
        try install()
        repeat { lastToken &+= 1 } while entries[lastToken] != nil
        let token = lastToken
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(chord.keyCode), chord.modifiers,
                                        EventHotKeyID(signature: Self.signature, id: token),
                                        GetEventDispatcherTarget(), UInt32(kEventHotKeyExclusive), &ref)
        AppLog.shortcuts.notice("registration.result rule=\(id.uuidString, privacy: .public) status=\(status)")
        guard status == noErr else { throw HotKeyFailure.os("注册", status) }
        guard let ref else { throw HotKeyFailure.noReference }
        entries[token] = Entry(id: id, reference: ref)
        return token
    }

    func unregister(_ token: UInt32) throws {
        guard let entry = entries[token] else { return }
        let status = UnregisterEventHotKey(entry.reference)
        AppLog.shortcuts.notice("unregistration.result rule=\(entry.id.uuidString, privacy: .public) status=\(status)")
        guard status == noErr else { throw HotKeyFailure.os("注销", status) }
        entries[token] = nil
    }

    func close() {
        for token in entries.keys { try? unregister(token) }
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        receive = nil
    }

    private func install() throws {
        guard handler == nil else { return }
        var types = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let status = InstallEventHandler(GetEventDispatcherTarget(), { _, event, context in
            guard let event, let context, Thread.isMainThread else { return OSStatus(eventNotHandledErr) }
            return MainActor.assumeIsolated {
                Unmanaged<CarbonHotKeys>.fromOpaque(context).takeUnretainedValue().handle(event)
            }
        }, types.count, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { throw HotKeyFailure.os("安装事件处理器", status) }
    }

    private func handle(_ event: EventRef) -> OSStatus {
        var key = EventHotKeyID()
        let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                       nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
        guard status == noErr, key.signature == Self.signature, let entry = entries[key.id] else {
            return OSStatus(eventNotHandledErr)
        }
        receive?(GetEventKind(event) == UInt32(kEventHotKeyPressed) ? .pressed : .released, key.id, entry.id)
        return noErr
    }
}

private enum HotKeyFailure: LocalizedError {
    case unsupported, reserved, noReference, os(String, OSStatus)

    var errorDescription: String? {
        switch self {
        case .unsupported: return "请使用 Command、Control 或 Option 加一个普通键，可加 Shift。"
        case .reserved: return "macOS 当前保留此组合。"
        case .noReference: return "Carbon 未返回有效注册引用。"
        case .os(let action, let status):
            if status == eventHotKeyExistsErr { return "系统拒绝\(action)：组合已占用或保留（OSStatus \(status)）。" }
            return "Carbon \(action)失败（OSStatus \(status)）。"
        }
    }
}

@MainActor final class ShortcutRecorder {
    private let engine: RuleEngine
    private var monitor: Any?
    private var pending: KeyChord?

    init(engine: RuleEngine) { self.engine = engine }

    func begin(_ id: UUID) {
        removeMonitor()
        engine.beginRecording(id)
        guard engine.recording != nil else { return }
        // Only AppToggle's own key window receives this monitor. Existing Carbon registrations
        // remain owned; the engine routes their events into recording, never into Toggle.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            let consumed = MainActor.assumeIsolated {
                guard let self else { return false }
                return self.capture(event) == nil
            }
            return consumed ? nil : event
        }
    }

    func cancel() {
        engine.cancelRecording()
        reconcile()
    }

    func reconcile() {
        guard engine.recording == nil else { return }
        removeMonitor()
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        pending = nil
    }

    private func capture(_ event: NSEvent) -> NSEvent? {
        guard engine.recording != nil else { return event }
        if event.type == .keyDown, !event.isARepeat {
            if event.keyCode == kVK_Escape {
                cancel()
            } else if let chord = KeyChord.candidate(event) {
                pending = chord
            } else {
                pending = nil
                engine.rejectRecording("请使用 Command、Control 或 Option 加一个普通键，可加 Shift。")
            }
        } else if event.type == .keyUp, let chord = pending, chord.keyCode == event.keyCode {
            // Commit after release so the same press cannot leak into a newly registered hotkey.
            engine.submitRecording(chord)
            reconcile()
        }
        return nil
    }
}
