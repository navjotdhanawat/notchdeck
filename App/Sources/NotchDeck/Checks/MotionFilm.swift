import AppKit
import NotchCore
import NotchShell
import SwiftUI

/// Films the real deck opening, changing its page and closing, on every display, with made-up data.
/// A backdrop hides everything else in that part of the screen.
struct MotionFilm {
    let folder: URL

    func run() async -> Bool {
        let demo = Demo()
        defer { demo.cleanUp() }
        let registry = CardRegistry(cards: CardCatalog.cards(storage: demo.storage, services: demo.services), storedIn: demo.storage)
        registry.startCards()
        let shell = DeckShell(registry: registry, followsPointer: false)
        shell.start()
        defer { registry.stopCards(); shell.stop() }
        let runs = await until { registry.phase(of: "files") == .running }
        guard runs, let main = NSScreen.screens.first, let files = try? demo.makeFiles() else { return false }
        for (number, deck) in shell.decks.enumerated() {
            let input = DeckInput(deck: deck)
            if number == 0 { _ = input.drag(to: 150); _ = input.drop(files, at: 150) } else { deck.open(.card("files")) }
            await pause(800)
            let area = deck.panel.frame
            deck.close("test")
            let backdrop = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
            backdrop.isReleasedWhenClosed = false
            backdrop.level = NSWindow.Level(rawValue: deck.panel.level.rawValue - 1)
            backdrop.contentView = NSHostingView(rootView: Wallpaper())
            backdrop.setFrame(area, display: true)
            backdrop.orderFrontRegardless()
            defer { backdrop.close() }
            await pause(600)
            let film = folder.appending(path: "display\(number + 1).mov")
            try? FileManager.default.removeItem(at: film)
            let task = Process()
            task.executableURL = URL(filePath: "/usr/sbin/screencapture")
            task.arguments = ["-x", "-v", "-V", "5", "-R\(Int(area.minX)),\(Int(main.frame.maxY - area.maxY)),\(Int(area.width)),\(Int(area.height))", film.path]
            guard (try? task.run()) != nil else { return false }
            await pause(1800)
            deck.open(.card("files")); await pause(1000)
            input.press(.right); await pause(700)
            deck.close("test")
            while task.isRunning { await pause(50) }
            guard FileManager.default.fileExists(atPath: film.path) else { return false }
        }
        return true
    }
}
