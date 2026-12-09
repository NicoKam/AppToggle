import Combine
import Foundation

public enum WindowAccessStatus: Equatable {
    case untrusted, trusted, revoked
}

@MainActor public protocol WindowAccessService {
    var isTrusted: Bool { get }
    func openSettings() throws
}

@MainActor public final class WindowAccessSettings: ObservableObject {
    @Published public private(set) var status: WindowAccessStatus = .untrusted
    @Published public private(set) var needsAttention = false
    @Published public private(set) var issue: String?
    private var observedTrust = false
    private let service: any WindowAccessService

    public init(service: any WindowAccessService) {
        self.service = service
        refresh()
    }

    public func refresh() {
        let trusted = service.isTrusted
        if trusted { observedTrust = true }
        let next: WindowAccessStatus = trusted ? .trusted : observedTrust ? .revoked : .untrusted
        if status != next {
            status = next
            AppLog.access.notice("trust.changed status=\(String(describing: next), privacy: .public)")
        }
        if trusted && needsAttention { needsAttention = false }
    }

    public func markNeeded() {
        refresh()
        if status != .trusted && !needsAttention { needsAttention = true }
    }

    // Called only by an explicit button. Opening settings is never equated with a grant.
    public func request() {
        issue = nil
        refresh()
        guard status != .trusted else { return }
        do { try service.openSettings() }
        catch { issue = "无法发起系统授权引导：\(error.localizedDescription)" }
        refresh()
    }
}
