import AppKit
import NotchCore
import NotchShell
import SwiftUI

/// Films the real deck on every display, with made-up data: opening, a narrower page and back, closing,
/// then opening and closing too quickly for any of it to finish. Once more with Reduce Motion.
/// Also asks macOS which window a click beside the deck would reach.
/// A backdrop hides everything else in that part of the screen.
struct MotionFilm {
    let folder: URL
    private let report = Report()

    func run() async -> Bool {
        let demo = Demo()
        defer { demo.cleanUp() }
        let registry = CardRegistry(cards: CardCatalog.cards(storage: demo.storage, services: demo.services), storedIn: demo.storage)
        registry.startCards()
        // Off until someone wants it. The player is made up, so nobody is asked for permission.
        registry.turnOn("media")
        let shell = DeckShell(registry: registry, followsPointer: false)
        shell.start()
        defer { registry.stopCards(); shell.stop() }
        let runs = await until { registry.phase(of: "files") == .running && registry.phase(of: "media") == .running }
        guard runs, let files = try? demo.makeFiles() else { return false }
        for (number, deck) in shell.decks.enumerated() {
            let input = DeckInput(deck: deck)
            if number == 0 { _ = input.drag(to: 150); _ = input.drop(files, at: 150) } else { deck.open(.card("files")) }
            await pause(800)
            let area = deck.panel.frame
            let backdrop = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
            backdrop.isReleasedWhenClosed = false
            // Above an installed NotchDeck too, whose notch would hide how small this one gets.
            backdrop.level = NSWindow.Level(rawValue: deck.panel.level.rawValue + 1)
            deck.panel.level = NSWindow.Level(rawValue: deck.panel.level.rawValue + 2)
            backdrop.contentView = NSHostingView(rootView: Wallpaper())
            backdrop.setFrame(area, display: true)
            backdrop.orderFrontRegardless()
            defer { backdrop.close() }
            deck.close("test")
            for reduced in [false, true] {
                deck.model.forceReduceMotion = reduced
                await pause(800)
                guard await film(deck, area: area, to: "display\(number + 1)\(reduced ? "-reduced" : "").mov") else { return false }
                report.check("display \(number + 1)\(reduced ? ", Reduce Motion" : ""): quick opening and closing ends at the notch",
                             await until { deck.panel.frame == deck.closedFrame })
            }
        }
        shell.decks.forEach { $0.panel.orderOut(nil) }
        await clicks(on: registry)
        return report.passed
    }

    private func film(_ deck: DeckController, area: NSRect, to name: String) async -> Bool {
        guard let main = NSScreen.screens.first else { return false }
        let film = folder.appending(path: name)
        try? FileManager.default.removeItem(at: film)
        let task = Process()
        task.executableURL = URL(filePath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-v", "-V", "10", "-R\(Int(area.minX)),\(Int(main.frame.maxY - area.maxY)),\(Int(area.width)),\(Int(area.height))", film.path]
        guard (try? task.run()) != nil else { return false }
        await pause(1800)
        deck.open(.card("files")); await pause(1100)
        deck.open(.card("media")); await pause(1000)
        deck.open(.card("files")); await pause(1000)
        deck.close("test"); await pause(900)
        for (open, closed) in [(180, 120), (90, 200), (250, 60)] {
            deck.open(); await pause(open)
            deck.close("test"); await pause(closed)
        }
        deck.open(); await pause(1000)
        deck.close("test")
        while task.isRunning { await pause(50) }
        return FileManager.default.fileExists(atPath: film.path)
    }

    /// Only asks which window is there. Nothing is clicked and the pointer stays where it is.
    /// These decks ignore the pointer, so a second one that follows it stands in for the real thing.
    private func clicks(on registry: CardRegistry) async {
        let shell = DeckShell(registry: registry)
        shell.start()
        defer { shell.stop() }
        for (number, deck) in shell.decks.enumerated() {
            let name = "display \(number + 1):"
            deck.panel.level = NSWindow.Level(rawValue: deck.panel.level.rawValue + 2)
            deck.open(.card("files"))
            await pause(1200)
            let frame = deck.panel.frame
            func hits(_ x: CGFloat, _ fromTop: CGFloat) -> Bool {
                NSWindow.windowNumber(at: NSPoint(x: frame.midX + x, y: frame.maxY - fromTop), belowWindowWithWindowNumber: 0) == deck.panel.windowNumber
            }
            let missed = stride(from: 4, through: 212, by: 8).flatMap { y in stride(from: -300, through: 300, by: 20).map { CGPoint(x: $0, y: y) } }
                .filter { !hits($0.x, $0.y) }
            report.check("\(name) the whole deck takes clicks, its glass edge too", missed.isEmpty)
            if !missed.isEmpty { print("  missed:", missed.map { "\(Int($0.x)),\(Int($0.y))" }.joined(separator: " ")) }
            report.check("\(name) the page pill takes clicks", stride(from: -80, through: 80, by: 10).allSatisfy { hits($0, 240) })
            let blocked = (1...64).filter { beside in [10, 100, 180].contains { hits(-320 - CGFloat(beside), $0) || hits(320 + CGFloat(beside), $0) } }
            print("\(name) beside the open deck its window takes clicks up to \(blocked.max() ?? 0) pt away")
            report.check("\(name) clicks beside the deck go through", (blocked.max() ?? 0) <= 24)
            deck.close("test")
            var last = 0
            let start = ContinuousClock.now
            while ContinuousClock.now - start < .milliseconds(900) {
                if [150, 200, 260, 330].contains(where: { hits($0, 12) || hits(-$0, 12) }) { last = Int((ContinuousClock.now - start) / .milliseconds(1)) }
                await pause(5)
            }
            print("\(name) it covers the menu bar beside the notch until \(last) ms after closing")
            report.check("\(name) the menu bar is free as soon as the deck has left it", last < 300)
        }
    }
}
