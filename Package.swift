// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Handoffs",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .executable(name: "handoffs", targets: ["HandoffsCLI"]),
        .executable(name: "handoffsd", targets: ["HandoffsDaemon"]),
    ],
    targets: [
        .executableTarget(name: "HandoffsCLI"),
        .executableTarget(name: "HandoffsDaemon"),
    ]
)
