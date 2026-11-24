// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PPH",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "pph", targets: ["pph"]),
    ],
    targets: [
        .target(name: "PPHCore"),
        .executableTarget(name: "pph", dependencies: ["PPHCore"]),
        .testTarget(name: "PPHCoreTests", dependencies: ["PPHCore"]),
    ]
)
