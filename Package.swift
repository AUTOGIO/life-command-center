// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LifeCommandCenter",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "LifeCommandCenterCore", targets: ["LifeCommandCenterCore"]),
        .executable(name: "life-cc", targets: ["LifeCommandCenterCLI"]),
        .executable(name: "LifeCommandCenterApp", targets: ["LifeCommandCenterApp"]),
    ],
    dependencies: [
        .package(path: "../../../40-49_Resources/gmt-brand-kit")
    ],
    targets: [
        .target(
            name: "LifeCommandCenterCore",
            dependencies: [],
            path: "Sources/LifeCommandCenterCore",
            resources: [
                .copy("Resources/tides2026.json")
            ]
        ),
        .executableTarget(
            name: "LifeCommandCenterCLI",
            dependencies: ["LifeCommandCenterCore"],
            path: "Sources/LifeCommandCenterCLI"
        ),
        .executableTarget(
            name: "LifeCommandCenterApp",
            dependencies: [
                "LifeCommandCenterCore",
                .product(name: "GMTBrandKit", package: "gmt-brand-kit"),
            ],
            path: "Sources/LifeCommandCenterApp",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("Charts"),
                .linkedFramework("EventKit"),
                .linkedFramework("AppIntents"),
                .linkedFramework("UserNotifications"),
            ]
        ),
        .testTarget(
            name: "LifeCommandCenterCoreTests",
            dependencies: ["LifeCommandCenterCore"],
            path: "Tests/LifeCommandCenterCoreTests"
        ),
    ]
)
