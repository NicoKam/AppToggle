import AppKit

@main @MainActor struct InstallSupport {
    static func main() {
        guard CommandLine.arguments.count == 3 else {
            fputs("Usage: install-support inspect|quit PROJECT_ROOT\n", stderr)
            exit(2)
        }
        let command = CommandLine.arguments[1]
        let root = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL.resolvingSymlinksInPath()
        let allowed = [root.appendingPathComponent("dist/AppToggle.app").path, "/Applications/AppToggle.app"]
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "local.apptoggle.mac").filter { !$0.isTerminated }
        for app in apps {
            let path = app.bundleURL?.standardizedFileURL.resolvingSymlinksInPath().path ?? "unknown"
            print("pid=\(app.processIdentifier) bundle=\(path) executable=\(app.executableURL?.path ?? "unknown")")
            guard allowed.contains(path) else {
                fputs("A different AppToggle instance is running; it will not be touched.\n", stderr)
                exit(2)
            }
        }
        guard command == "quit" else { exit(command == "inspect" ? 0 : 2) }
        for app in apps { _ = app.terminate() }
        let deadline = Date.now.addingTimeInterval(5)
        while apps.contains(where: { !$0.isTerminated }), Date.now < deadline {
            RunLoop.main.run(until: .now.addingTimeInterval(0.05))
        }
        guard apps.allSatisfy(\.isTerminated) else {
            fputs("AppToggle did not accept normal quit; quit it from its menu and retry. No force kill was used.\n", stderr)
            exit(2)
        }
        print("managed instances normally quit")
    }
}
