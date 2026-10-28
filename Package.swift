// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PowerBar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "PowerCore",
            linkerSettings: [.linkedLibrary("sqlite3"), .linkedFramework("IOKit")]
        ),
        .executableTarget(name: "PowerBar", dependencies: ["PowerCore"]),
        .testTarget(name: "PowerCoreTests", dependencies: ["PowerCore"]),
    ]
)
