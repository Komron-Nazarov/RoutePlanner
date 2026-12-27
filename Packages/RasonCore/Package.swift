// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RasonCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "RasonCore", targets: ["RasonCore"])
    ],
    targets: [
        .target(name: "RasonCore"),
        .testTarget(name: "RasonCoreTests", dependencies: ["RasonCore"])
    ]
)
