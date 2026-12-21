// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SplitKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "SplitKit", targets: ["SplitKit"]),
    ],
    targets: [
        .target(name: "SplitKit"),
        .testTarget(name: "SplitKitTests", dependencies: ["SplitKit"]),
    ]
)
