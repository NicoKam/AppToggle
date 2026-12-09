import AppKit
import AppToggleCore
import Carbon

@MainActor enum NativeStartupContext {
    static var current: StartupKind {
        if ProcessInfo.processInfo.arguments.contains("--background") { return .background }
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return .manual }
        let reason = event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
        if reason == OSType(keyAELaunchedAsLogInItem) { return .loginItem }
        if reason == OSType(keyAELaunchedAsServiceItem) { return .background }
        return .manual
    }
}
