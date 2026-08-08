// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "eggbabeWebP",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "WebPCore", targets: ["WebPCore"]),
        .executable(name: "eggbabeWebP", targets: ["eggbabeWebP"]),
    ],
    targets: [
        .target(name: "WebPCore"),
        .executableTarget(
            name: "eggbabeWebP",
            dependencies: ["WebPCore"]
        ),
        .testTarget(
            name: "WebPCoreTests",
            dependencies: ["WebPCore"]
        ),
    ]
)
