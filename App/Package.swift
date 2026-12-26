// swift-tools-version: 6.2
import PackageDescription

// Wires everything together. The only package that sees every other one.
let package = Package(
    name: "App",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "../Packages/Core"), .package(path: "../Packages/DesignSystem"),
        .package(path: "../Packages/Services"), .package(path: "../Packages/Shell"), .package(path: "../Packages/Features"),
        // Updates. The reason is in DECISIONS.md, number 53.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        // What agents run. It has no dependencies, so it starts fast.
        .executableTarget(name: "notchdeck-hook"),
        .executableTarget(
            name: "NotchDeck",
            dependencies: [
                .product(name: "NotchCore", package: "Core"), .product(name: "NotchDesign", package: "DesignSystem"),
                .product(name: "NotchServices", package: "Services"), .product(name: "NotchShell", package: "Shell"),
                .product(name: "AgentsCard", package: "Features"), .product(name: "FilesCard", package: "Features"), .product(name: "ClipboardCard", package: "Features"), .product(name: "MediaCard", package: "Features"), .product(name: "LevelsCard", package: "Features"), .product(name: "CalendarCard", package: "Features"),
                .product(name: "HelloCard", package: "Features"), .product(name: "PilotCard", package: "Features"),
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
