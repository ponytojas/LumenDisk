// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "LumenDisk",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "LumenDisk", targets: ["LumenDisk"])
    ],
    targets: [
        .executableTarget(
            name: "LumenDisk",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "LumenDiskTests",
            dependencies: ["LumenDisk"],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        )
    ]
)
