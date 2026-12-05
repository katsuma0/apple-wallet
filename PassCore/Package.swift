// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PassCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "PassCore", targets: ["PassCore"])
    ],
    targets: [
        .target(name: "PassCore"),
        .testTarget(name: "PassCoreTests", dependencies: ["PassCore"])
    ]
)
