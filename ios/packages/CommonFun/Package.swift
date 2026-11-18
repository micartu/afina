// swift-tools-version:5.11
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "CommonFun",
    platforms: [
        .iOS(.v17),
        .macOS(.v10_15)
    ],
    products: [
        // Products define the executables and libraries a package produces, and make them visible to other packages.
        .library(
            name: "CommonFun",
            targets: ["CommonFun"]
        )
    ],
    dependencies: [
        // Dependencies declare other packages that this package depends on.
        // .package(url: /* package url */, from: "1.0.0"),
        .package(path: "../LocaFun/")
    ],
    targets: [
        // Targets are the basic building blocks of a package. A target can define a module or a test suite.
        // Targets can depend on other targets in this package, and on products in packages this package depends on.
        .target(
            name: "CommonFun",
            dependencies: [
                "LocaFun"
            ]
        ),
        .testTarget(
            name: "CommonFunTests",
            dependencies: ["CommonFun"]
        )
    ]
)
