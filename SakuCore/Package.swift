// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SakuCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "SakuCore", targets: ["SakuCore"])
    ],
    targets: [
        .target(name: "SakuCore"),
        .testTarget(name: "SakuCoreTests", dependencies: ["SakuCore"])
    ]
)
