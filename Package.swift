// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeskCrabs",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "DeskCrabs",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "DeskCrabsTests",
            dependencies: ["DeskCrabs"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
