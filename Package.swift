// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "dove",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Dove", targets: ["Dove"]),
        .library(name: "DoveCore", targets: ["DoveCore"])
    ],
    targets: [
        .target(
            name: "DoveRealtime",
            publicHeadersPath: "include"
        ),
        .target(
            name: "DoveCore",
            dependencies: ["DoveRealtime"]
        ),
        .executableTarget(
            name: "Dove",
            dependencies: ["DoveCore"]
        ),
        .executableTarget(
            name: "DoveCheck",
            dependencies: ["DoveCore"]
        )
    ]
)
