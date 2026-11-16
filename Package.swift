// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "apple-reminders-mcp",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", exact: "0.12.1"),
    ],
    targets: [
        .target(name: "RemindersCore"),
        // What the server presents: its tools and their descriptions. Apart
        // from the executable so the unit tests can import it.
        .target(name: "ServerInterface", dependencies: ["RemindersCore", .product(name: "MCP", package: "swift-sdk")]),
        .executableTarget(name: "reminders-bridge", dependencies: ["RemindersCore"]),
        .executableTarget(
            name: "apple-reminders-mcp",
            dependencies: ["RemindersCore", "ServerInterface", .product(name: "MCP", package: "swift-sdk")],
            exclude: ["Info.plist"],
            // Embeds Info.plist in the binary: its name and Reminders usage
            // reason are what macOS shows when asking for access, with no
            // app bundle needed.
            linkerSettings: [.unsafeFlags([
                "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                "-Xlinker", Context.packageDirectory + "/Sources/apple-reminders-mcp/Info.plist",
            ])]
        ),
        // No Reminders access needed; `swift test` runs these alone.
        .testTarget(name: "UnitTests", dependencies: ["RemindersCore", "ServerInterface", .product(name: "MCP", package: "swift-sdk")]),
        // Drives the installed server over stdio, against real Reminders;
        // skipped unless run with scripts/test.sh.
        .testTarget(name: "EndToEndTests"),
    ],
    swiftLanguageModes: [.v5]
)
