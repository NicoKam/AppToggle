public enum StartupKind: Equatable, Sendable {
    case manual, loginItem, background
}

// One offer per manual startup. Permission is freshly supplied, never cached here.
@MainActor public final class StartupGuide {
    private var manualEvaluated = false

    public init() {}

    @discardableResult public func offer(kind: StartupKind, isTrusted: Bool) -> Bool {
        guard kind == .manual, !manualEvaluated else { return false }
        manualEvaluated = true
        return !isTrusted
    }
}
