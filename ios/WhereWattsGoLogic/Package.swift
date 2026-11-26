// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "WhereWattsGoLogic",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "WhereWattsGoLogic", targets: ["WhereWattsGoLogic"])],
    dependencies: [.package(name: "HybridKit", path: "../Kit")],
    targets: [
        .target(name: "WhereWattsGoLogic"),
        .testTarget(name: "WhereWattsGoLogicTests", dependencies: [
            "WhereWattsGoLogic", .product(name: "HybridKit", package: "HybridKit"),
        ]),
    ]
)
