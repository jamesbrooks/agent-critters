// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgentCritters",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "AgentCritters",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "AgentCrittersTests",
            dependencies: ["AgentCritters"]
        ),
    ]
)
