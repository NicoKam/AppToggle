import Foundation

@MainActor public protocol RuleNoticeScheduler {
    func schedule(after delay: TimeInterval, action: @escaping @MainActor () -> Void) -> @MainActor () -> Void
}

@MainActor public struct MainQueueNoticeScheduler: RuleNoticeScheduler {
    public init() {}

    public func schedule(after delay: TimeInterval, action: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        let work = DispatchWorkItem { MainActor.assumeIsolated { action() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        return { work.cancel() }
    }
}
