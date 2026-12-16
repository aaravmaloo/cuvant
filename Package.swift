// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Duosor",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Duosor"),
        .testTarget(name: "DuosorTests", dependencies: ["Duosor"], exclude: ["Screens"]),
    ],
    swiftLanguageModes: [.v5]
)
