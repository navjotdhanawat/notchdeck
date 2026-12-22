import AppKit
import NotchDesign
import SwiftUI

enum Capture {
    /// Saves one of this app's own windows as a PNG. Returns how it was captured.
    @discardableResult
    static func save(_ window: NSWindow, to url: URL) -> String {
        let task = Process()
        task.executableURL = URL(filePath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-o", "-l\(window.windowNumber)", url.path]
        task.standardError = FileHandle.nullDevice
        try? FileManager.default.removeItem(at: url)
        if (try? task.run()) != nil { task.waitUntilExit() }
        if FileManager.default.fileExists(atPath: url.path) { return "screencapture" }

        guard let view = window.contentView,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return "failed" }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        do {
            try bitmap.representation(using: .png, properties: [:])?.write(to: url)
            return "cacheDisplay (no Screen Recording permission)"
        } catch { return "failed: \(error.localizedDescription)" }
    }

    /// The real panel over a test backdrop that hides everything else in that area, so the glass
    /// can be judged without capturing anyone's screen.
    static func glass(_ panel: NSWindow, to url: URL) async {
        guard let main = NSScreen.screens.first else { return }
        let backdrop = NSWindow(contentRect: panel.frame, styleMask: .borderless, backing: .buffered, defer: false)
        backdrop.isReleasedWhenClosed = false
        backdrop.level = NSWindow.Level(rawValue: panel.level.rawValue - 1)
        backdrop.contentView = NSHostingView(rootView: Wallpaper())
        backdrop.setFrame(panel.frame, display: true)
        backdrop.orderFrontRegardless()
        panel.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(500))
        let frame = panel.frame
        let task = Process()
        task.executableURL = URL(filePath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-R\(Int(frame.minX)),\(Int(main.frame.maxY - frame.maxY)),\(Int(frame.width)),\(Int(frame.height))", url.path]
        try? task.run()
        task.waitUntilExit()
        backdrop.close()
    }
}

/// Bright on purpose, with hard edges, so the glass has something to show.
struct Wallpaper: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Swatch(0xF3D9B1).color, Swatch(0xE58F65).color, Swatch(0x3F6C7A).color]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            for index in 0..<7 {
                var hill = Path()
                let y = size.height * (0.35 + 0.11 * Double(index))
                hill.move(to: CGPoint(x: 0, y: y))
                for x in stride(from: 0, through: size.width + 8, by: 8) {
                    hill.addLine(to: CGPoint(x: x, y: y + sin(x / 70 + Double(index) * 1.7) * 14))
                }
                hill.addLine(to: CGPoint(x: size.width, y: size.height))
                hill.addLine(to: CGPoint(x: 0, y: size.height))
                context.fill(hill, with: .color(Swatch(0xF7EBD8).mixed(with: Swatch(0x2B5563), amount: Double(index) / 6).color))
            }
        }
    }
}
