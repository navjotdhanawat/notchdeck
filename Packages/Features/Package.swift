// swift-tools-version: 6.2
import Foundation
import PackageDescription

// One target per card. A card never lists another card, or the shell.
let main: [SwiftSetting] = [.defaultIsolation(MainActor.self)]
let kit: [Target.Dependency] = [
    .product(name: "NotchCore", package: "Core"), .product(name: "NotchDesign", package: "DesignSystem"),
    .product(name: "NotchServices", package: "Services"),
]
let cards = ["AgentsCard", "FilesCard", "ClipboardCard", "MediaCard", "CalendarCard", "LevelsCard", "PilotCard", "HelloCard"]

let package = Package(
    name: "Features",
    platforms: [.macOS(.v26)],
    products: cards.map { .library(name: $0, targets: [$0]) },
    dependencies: [.package(path: "../Core"), .package(path: "../DesignSystem"), .package(path: "../Services")],
    targets: cards.map { .target(name: $0, dependencies: kit, swiftSettings: main) }
        // Tests are picked up once their folder exists.
        + cards.filter { FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/Tests/\($0)Tests") }
            .map { .testTarget(name: $0 + "Tests", dependencies: [.target(name: $0)] + kit, swiftSettings: main) }
)
