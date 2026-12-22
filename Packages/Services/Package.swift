// swift-tools-version: 6.2
import PackageDescription

// macOS behind protocols. Cards get these through their initializers.
let main: [SwiftSetting] = [.defaultIsolation(MainActor.self)]
let package = Package(
    name: "Services",
    platforms: [.macOS(.v26)],
    products: [.library(name: "NotchServices", targets: ["NotchServices"])],
    dependencies: [.package(path: "../Core")],
    targets: [
        .target(name: "NotchServices", dependencies: [.product(name: "NotchCore", package: "Core")], swiftSettings: main),
        .testTarget(name: "NotchServicesTests", dependencies: ["NotchServices"], swiftSettings: main),
    ]
)
