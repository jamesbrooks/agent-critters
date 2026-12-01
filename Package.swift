// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgentCritters",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "AgentCritters",
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "AgentCrittersTests",
            dependencies: ["AgentCritters"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
