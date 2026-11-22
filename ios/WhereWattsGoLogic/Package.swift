// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WhereWattsGoLogic",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "WhereWattsGoLogic", targets: ["WhereWattsGoLogic"])],
    targets: [
        .target(name: "WhereWattsGoLogic"),
        .testTarget(name: "WhereWattsGoLogicTests", dependencies: ["WhereWattsGoLogic"]),
    ]
)
