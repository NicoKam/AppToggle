// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AppToggle",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "AppToggle", targets: ["AppToggle"]),
        .executable(name: "AppToggleBehavior", targets: ["AppToggleBehavior"])
    ],
    dependencies: [
        .package(path: "Vendor/KeyboardShortcuts")
    ],
    targets: [
        .target(name: "AppToggleCarbon", linkerSettings: [.linkedFramework("Carbon")]),
        .target(name: "AppToggleCore"),
        .executableTarget(name: "AppToggle", dependencies: [
            "AppToggleCore", "AppToggleCarbon", .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")
        ]),
        .executableTarget(name: "AppToggleBehavior", dependencies: ["AppToggleCore"], path: "Tests/AppToggleCoreTests")
    ]
)
