// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DesignSystem",
    platforms: [.macOS(.v26)],
    products: [.library(name: "NotchDesign", targets: ["NotchDesign"])],
    targets: [
        .target(name: "NotchDesign", swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "NotchDesignTests", dependencies: ["NotchDesign"]),
    ]
)
