// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Cuvant",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Cuvant"),
        .testTarget(name: "CuvantTests", dependencies: ["Cuvant"], exclude: ["Screens"]),
    ],
    swiftLanguageModes: [.v5]
)
