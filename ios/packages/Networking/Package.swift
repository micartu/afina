// swift-tools-version:5.11
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Networking",
    platforms: [
        .iOS(.v17),
        .macOS(.v10_15)
    ],
    products: [
        .library(
            name: "Networking",
            targets: ["Networking"]
        )
    ],
    dependencies: [
        .package(path: "../CommonFun/"),
        .package(path: "../CommonNetworking/"),
        .package(path: "../KeyValueStorage/"),
        .package(path: "../NetworkingTestMocks/")
    ],
    targets: [
        .target(
            name: "Networking",
            dependencies: [
                "CommonFun",
                "CommonNetworking",
                "KeyValueStorage"
            ]
        ),
        .testTarget(
            name: "NetworkingTests",
            dependencies: [
                "Networking",
                "NetworkingTestMocks",
            ]
        )
    ]
)
