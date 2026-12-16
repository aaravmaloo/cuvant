// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OpenDive",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "OpenDive"),
        .testTarget(name: "OpenDiveTests", dependencies: ["OpenDive"], exclude: ["Screens"]),
    ],
    swiftLanguageModes: [.v5]
)
