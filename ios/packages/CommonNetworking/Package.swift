// swift-tools-version:5.11
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "CommonNetworking",
    platforms: [
        .iOS(.v17),
        .macOS(.v10_15)
    ],
    products: [
        // Products define the executables and libraries a package produces, and make them visible to other packages.
        .library(
            name: "CommonNetworking",
            targets: ["CommonNetworking"]
        )
    ],
    dependencies: [
    ],
    targets: [
        .target(
            name: "CommonNetworking",
            dependencies: []
        )
    ]
)
