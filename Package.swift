// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PPH",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "pph", targets: ["pph"]),
        .executable(name: "PPHApp", targets: ["PPHApp"]),
    ],
    targets: [
        .target(name: "PPHCore"),
        .executableTarget(name: "pph", dependencies: ["PPHCore"]),
        .executableTarget(name: "PPHApp", dependencies: ["PPHCore"]),
        .testTarget(name: "PPHCoreTests", dependencies: ["PPHCore"]),
    ]
)
