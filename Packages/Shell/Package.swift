// swift-tools-version: 6.2
import PackageDescription

// The deck itself. It lists no card, so it cannot name one.
let main: [SwiftSetting] = [.defaultIsolation(MainActor.self)]
let package = Package(
    name: "Shell",
    platforms: [.macOS(.v26)],
    products: [.library(name: "NotchShell", targets: ["NotchShell"])],
    dependencies: [.package(path: "../Core"), .package(path: "../DesignSystem")],
    targets: [
        .target(name: "NotchShell", dependencies: [
            .product(name: "NotchCore", package: "Core"), .product(name: "NotchDesign", package: "DesignSystem"),
        ], swiftSettings: main),
        .testTarget(name: "NotchShellTests", dependencies: ["NotchShell"], swiftSettings: main),
    ]
)
