// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Core",
    platforms: [.macOS(.v26)],
    products: [.library(name: "NotchCore", targets: ["NotchCore"])],
    targets: [
        .target(name: "NotchCore", swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"],
                    swiftSettings: [.defaultIsolation(MainActor.self)]),
    ]
)
