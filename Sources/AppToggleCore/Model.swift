import Foundation

public struct KeyChord: Hashable, Codable, Sendable {
    public let keyCode: UInt16
    public let modifiers: UInt32

    public init(keyCode: UInt16, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

public struct AppTarget: Equatable, Sendable {
    public let bundleID: String
    public let url: URL
    public let name: String

    public init(bundleID: String, url: URL, name: String) {
        self.bundleID = bundleID
        self.url = url
        self.name = name
    }
}

public struct AppRule: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var bundleID: String
    public var path: String
    public var name: String
    public var enabled: Bool
    public var chord: KeyChord?

    public init(target: AppTarget) {
        id = UUID()
        bundleID = target.bundleID
        path = target.url.path
        name = target.name
        enabled = true
        chord = nil
    }

    mutating func updateTarget(_ target: AppTarget) {
        bundleID = target.bundleID
        path = target.url.path
        name = target.name
    }
}

@MainActor public protocol RulePersistence {
    func load() throws -> [AppRule]
    func save(_ rules: [AppRule]) throws
    func loadSettingsShortcut() throws -> KeyChord?
    func saveSettingsShortcut(_ chord: KeyChord?) throws
}

@MainActor public struct DefaultsRules: RulePersistence {
    private let defaults: UserDefaults
    private let key = "rules.v1"
    private let settingsKey = "settingsShortcut.v1"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() throws -> [AppRule] {
        guard let raw = defaults.object(forKey: key) else { return [] }
        guard let data = raw as? Data else { throw CocoaError(.coderReadCorrupt) }
        return try JSONDecoder().decode([AppRule].self, from: data)
    }

    public func save(_ rules: [AppRule]) throws {
        defaults.set(try JSONEncoder().encode(rules), forKey: key)
    }

    public func loadSettingsShortcut() throws -> KeyChord? {
        guard let raw = defaults.object(forKey: settingsKey) else { return nil }
        guard let data = raw as? Data else { throw CocoaError(.coderReadCorrupt) }
        return try JSONDecoder().decode(KeyChord.self, from: data)
    }

    public func saveSettingsShortcut(_ chord: KeyChord?) throws {
        if let chord { defaults.set(try JSONEncoder().encode(chord), forKey: settingsKey) }
        else { defaults.removeObject(forKey: settingsKey) }
    }
}

@MainActor public protocol TargetResolver {
    func inspect(_ url: URL) -> AppTarget?
    func locate(_ bundleID: String) -> URL?
}

@MainActor public protocol HotKeyRegistry {
    func register(_ chord: KeyChord, for id: UUID) throws -> UInt32
    func unregister(_ token: UInt32) throws
}

public enum HotKeyEvent: Sendable {
    case pressed, released
}

public struct AppWindowState: Equatable, Sendable {
    public let minimized: Bool
    public let fullScreen: Bool

    public init(minimized: Bool, fullScreen: Bool) {
        self.minimized = minimized
        self.fullScreen = fullScreen
    }
}

public enum ToggleIntent: Equatable, Sendable {
    case launch, activate, unhideAndActivate, hide, reopen, restoreMinimized, keepVisible

    public init(running: Bool, hidden: Bool, frontmost: Bool, windows: [AppWindowState]) {
        if !running { self = .launch }
        else if windows.isEmpty { self = .reopen }
        else if windows.allSatisfy(\.minimized) { self = .restoreMinimized }
        else if hidden { self = .unhideAndActivate }
        // Any full-screen normal window protects the entire application from hide,
        // including a full-screen window in another Space beside ordinary windows.
        else if windows.contains(where: \.fullScreen) { self = frontmost ? .keepVisible : .activate }
        else { self = frontmost ? .hide : .activate }
    }
}

public typealias ToggleOperation = @MainActor () async throws -> Void

@MainActor public protocol ToggleDriver {
    // Determine the intent synchronously from the current desktop, not from stored toggle state.
    func prepare(_ target: AppTarget, operationID: UUID) -> ToggleOperation
}

public enum LoginStatus: Equatable {
    case disabled, enabled, awaitingApproval, unavailable, unknown
}

@MainActor public protocol LoginService {
    var status: LoginStatus { get }
    func enable() throws
    func disable() throws
}
