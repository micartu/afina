// swift-tools-version:5.11
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "NetworkingTestMocks",
    platforms: [
        .iOS(.v17),
        .macOS(.v10_15)
    ],
    products: [
        .library(
            name: "NetworkingTestMocks",
            targets: ["NetworkingTestMocks"]
        )
    ],
    dependencies: [
        .package(path: "../CommonNetworking/")
    ],
    targets: [
        .target(
            name: "NetworkingTestMocks",
            dependencies: ["CommonNetworking"]
        )
    ]
)
