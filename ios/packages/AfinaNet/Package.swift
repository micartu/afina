// swift-tools-version:5.11
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "AfinaNet",
    platforms: [
        .iOS(.v17),
        .macOS(.v10_15)
    ],
    products: [
        .library(
            name: "AfinaNet",
            targets: ["AfinaNet"]
        )
    ],
    dependencies: [
        .package(path: "../CommonFun/"),
        .package(path: "../CommonNetworking/"),
        .package(path: "../KeyValueStorage/"),
        .package(path: "../Networking/"),
        .package(path: "../NetworkingTestMocks/")
    ],
    targets: [
        .target(
            name: "AfinaNet",
            dependencies: [
                "CommonFun",
                "CommonNetworking",
                "KeyValueStorage",
                "Networking"
            ]
        ),
        .testTarget(
            name: "AfinaNetTests",
            dependencies: [
                "AfinaNet",
                "NetworkingTestMocks",
            ]
        )
    ]
)
