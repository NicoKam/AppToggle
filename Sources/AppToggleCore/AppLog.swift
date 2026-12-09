import OSLog

public enum AppLog {
    public static let lifecycle = Logger(subsystem: "local.apptoggle.mac", category: "lifecycle")
    public static let shortcuts = Logger(subsystem: "local.apptoggle.mac", category: "shortcuts")
    public static let rules = Logger(subsystem: "local.apptoggle.mac", category: "rules")
    public static let toggle = Logger(subsystem: "local.apptoggle.mac", category: "toggle")
    public static let access = Logger(subsystem: "local.apptoggle.mac", category: "access")
}
