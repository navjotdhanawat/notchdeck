import AppKit
import NotchCore
import NotchShell
import SwiftUI

/// Wakes the pet over a dark and a light backdrop, takes pictures and measures what it costs. Under a minute.
struct PetCheck {
    let folder: URL
    private let report = Report()

    func run() async -> Bool {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let card = StubCard("alpha"), registry = CardRegistry(cards: [card])
        registry.startCards()
        _ = await until { registry.phase(of: "alpha") == .running }
        let shell = DeckShell(registry: registry, followsPointer: false)
        shell.start()
        defer { registry.stopCards(); shell.stop() }
        guard let deck = shell.decks.first(where: { $0.model.geometry.hasNotch }) ?? shell.decks.first else { return false }
        report.context = { "pet \(String(describing: registry.pet)), \(deck.model.look)" }
        let level = deck.panel.level.rawValue, screen = DeckInput(deck: deck).screenFrame
        deck.panel.level = NSWindow.Level(rawValue: level + 4)
        let area = NSRect(x: screen.midX - 210, y: screen.maxY - 150, width: 420, height: 150)
        let backdrop = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
        backdrop.isReleasedWhenClosed = false
        backdrop.level = NSWindow.Level(rawValue: level + 1)
        backdrop.orderFrontRegardless()
        defer { backdrop.close() }

        for dark in [true, false] {
            let name = dark ? "dark" : "light"
            backdrop.contentView = dark ? NSHostingView(rootView: AnyView(Color(white: 0.13))) : NSHostingView(rootView: AnyView(Wallpaper()))
            await pause(300)
            let empty = await Shot.take(area, to: folder.appending(path: "\(name)-0-asleep.png"))
            card.live = LiveInfo(urgency: 1, label: "Listening")
            card.light = dark ? NotchLight(.aurora, .listening) : nil
            card.pet = .listen
            let start = ContinuousClock.now
            for (number, moment) in [250, 550, 900, 1200, 2200].enumerated() {
                try? await Task.sleep(until: start + .milliseconds(moment))
                await Shot.take(area, to: folder.appending(path: "\(name)-\(number + 1)-\(moment)ms.png"))
            }
            report.check("\(name): it is out, under the deck, and lets clicks through", shell.petWindow.map { $0.isVisible && $0.ignoresMouseEvents && $0.level.rawValue < deck.panel.level.rawValue } == true)
            if dark { await cost("listening") }
            card.pet = .peek
            await pause(1200)
            await Shot.take(area, to: folder.appending(path: "\(name)-6-peek.png"))
            if dark { await cost("peeking") }
            for (pose, moment) in [(PetPose.think, 900), (.cheer, 180), (.nod, 150)] {
                card.pet = pose
                for part in 1...2 {
                    await pause(moment)
                    await Shot.take(area, to: folder.appending(path: "\(name)-7-\(pose)-\(part).png"))
                }
                await pause(500)
            }
            card.pet = nil; card.light = nil; card.live = nil
            report.check("\(name): it goes back in and nothing of it is left", await until(2) { shell.petWindow == nil })
            await pause(700)
            if dark { await cost("asleep") }
            let after = await Shot.take(area, to: folder.appending(path: "\(name)-8-gone.png"))
            report.check("\(name): the notch looks as before", Shot.same(empty, after))
        }
        card.pet = .listen
        await pause(300)
        card.pet = nil
        await pause(60)
        card.pet = .listen
        report.check("woken again on its way in, it stays", await until { shell.petWindow != nil })
        await pause(1500)
        report.check("and is still there", shell.petWindow?.isVisible == true)
        deck.open()
        report.check("the open deck sends it in", await until(2) { shell.petWindow == nil })
        return report.passed
    }

    private func cost(_ name: String) async {
        let before = Shot.cpuSeconds()
        await pause(3000)
        print("\(name): \(((Shot.cpuSeconds() - before) / 3 * 100).formatted(.number.precision(.fractionLength(2))))% CPU, \(Shot.memory()) MB")
    }
}

enum Shot {
    /// A part of the screen. Waits without holding up the animation in it.
    @discardableResult static func take(_ area: NSRect, to url: URL) async -> Data? {
        guard let main = NSScreen.screens.first else { return nil }
        let task = Process()
        task.executableURL = URL(filePath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-R\(Int(area.minX)),\(Int(main.frame.maxY - area.maxY)),\(Int(area.width)),\(Int(area.height))", url.path]
        guard (try? task.run()) != nil else { return nil }
        while task.isRunning { await pause(10) }
        return NSImage(contentsOf: url)?.tiffRepresentation
    }

    /// Equal but for one level of color, which the screen's own rounding changes between two pictures of a still window.
    static func same(_ one: Data?, _ other: Data?) -> Bool {
        guard let one = one.flatMap(NSBitmapImageRep.init(data:)), let other = other.flatMap(NSBitmapImageRep.init(data:)),
              one.bitsPerSample == 8, one.bytesPerRow == other.bytesPerRow, one.pixelsHigh == other.pixelsHigh,
              let a = one.bitmapData, let b = other.bitmapData else { return false }
        return (0..<one.bytesPerRow * one.pixelsHigh).allSatisfy { abs(Int(a[$0]) - Int(b[$0])) <= 1 }
    }

    static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }

    static func memory() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return Int(info.phys_footprint / 1_000_000)
    }
}
