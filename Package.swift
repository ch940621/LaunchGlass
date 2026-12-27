// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LaunchGlass",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "LaunchGlass", targets: ["QLaunchpad"])
    ],
    dependencies: [],
    targets: [
        .target(
            name: "CMultitouch",
            path: "Sources/CMultitouch"
        ),
        .target(
            name: "QLaunchpadCore",
            path: "Sources/QLaunchpadCore"
        ),
        .executableTarget(
            name: "QLaunchpad",
            dependencies: [
                "CMultitouch",
                "QLaunchpadCore",
            ],
            path: "Sources/QLaunchpad",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "QLaunchpadCoreTests",
            dependencies: ["QLaunchpadCore"],
            path: "Tests/QLaunchpadCoreTests",
            resources: [
                .process("Fixtures")
            ]
        )
    ]
)
