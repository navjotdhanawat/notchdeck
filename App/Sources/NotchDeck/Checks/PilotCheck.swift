#if DEBUG
import AppKit
import NotchCore
import NotchShell
import PilotCard
import SwiftUI

/// Installs the Pilot mock, runs it and takes a picture of every light. Debug builds only. About a minute.
/// Backdrops hide the owner's screen in every picture.
struct PilotCheck {
    let folder: URL
    private let report = Report()

    func run() async -> Bool {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let demo = Demo()
        defer { demo.cleanUp() }
        let registry = CardRegistry(cards: CardCatalog.cards(storage: demo.storage, services: demo.services), storedIn: demo.storage)
        registry.startCards()
        let shell = DeckShell(registry: registry, followsPointer: false)
        shell.start()
        defer { registry.stopCards(); shell.stop() }
        guard let deck = shell.decks.first(where: { $0.model.geometry.hasNotch }) ?? shell.decks.first,
              let pilot = registry.card("pilot") as? PilotCard else { return false }
        report.context = { "\(registry.phase(of: "pilot")), \(deck.model.look), light \(String(describing: shell.light))" }
        let installed = demo.storage.appending(path: "Pilot"), partial = demo.storage.appending(path: "Pilot.partial")
        func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
        _ = await until { registry.phase(of: "files") == .running }

        report.check("Pilot is not in the deck before it is installed", !deck.model.pages.contains(.card("pilot")))
        let settings = SettingsWindow(registry: registry), window = settings.make()
        window.orderFrontRegardless()
        await pause(300)
        settings.go(to: "pilot"); await pause(400)
        Capture.save(window, to: folder.appending(path: "settings-1-offer.png"))
        registry.turnOn("pilot")
        await pause(1500)
        Capture.save(window, to: folder.appending(path: "settings-2-installing.png"))
        deck.open(.card("pilot")); await pause(800)
        await Capture.glass(deck.panel, to: folder.appending(path: "page-1-installing.png"))
        report.check("a download is under way", exists(partial) && !exists(installed))
        registry.turnOff("pilot")
        report.check("Cancel leaves nothing", await until { !exists(partial) } && !exists(installed) && !deck.model.pages.contains(.card("pilot")))
        registry.turnOn("pilot")
        report.check("a second try installs and starts it", await until(20) { registry.phase(of: "pilot") == .running } && exists(installed))
        settings.go(to: "pilot"); await pause(400)
        Capture.save(window, to: folder.appending(path: "settings-3-installed.png"))
        settings.go(to: "hello"); await pause(400)
        Capture.save(window, to: folder.appending(path: "settings-4-cards.png"))
        window.close()
        deck.open(.card("pilot")); await pause(900)
        await Capture.glass(deck.panel, to: folder.appending(path: "page-2-examples.png"))
        deck.close("test"); await pause(700)

        // Above everything, an installed NotchDeck too.
        let level = deck.panel.level.rawValue
        deck.panel.level = NSWindow.Level(rawValue: level + 3)
        let area = DeckInput(deck: deck).screenFrame
        let backdrop = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
        backdrop.isReleasedWhenClosed = false
        backdrop.ignoresMouseEvents = true
        backdrop.level = NSWindow.Level(rawValue: level + 1)
        backdrop.contentView = NSHostingView(rootView: Wallpaper().overlay(.black.opacity(0.55)))
        backdrop.orderFrontRegardless()
        defer { backdrop.close() }
        let near = NSRect(x: area.midX - 260, y: area.maxY - 130, width: 520, height: 130)

        for effect in LightEffect.allCases {
            pilot.show(effect)
            report.check("\(effect.rawValue) comes", await until { shell.light?.effect == effect && shell.lightWindow != nil })
            await pause(700)
            let place = effect == .screenEdge ? area : near
            let one = shoot(place, "light-\(effect.rawValue)-1"); await pause(450)
            let two = shoot(place, "light-\(effect.rawValue)-2")
            report.check("\(effect.rawValue) moves", one != nil && one != two)
        }
        deck.model.forceReduceMotion = true
        pilot.show(.trace); await pause(900)
        let one = shoot(near, "light-reduced-1"); await pause(450)
        report.check("Reduce Motion: it holds still", one != nil && one == shoot(near, "light-reduced-2"))
        deck.model.forceReduceMotion = false

        pilot.show(.aurora)
        shell.toggle("pilot")
        report.check("the shortcut listens and leaves the deck closed", deck.model.phase == .closed && registry.liveCard?.id == "pilot")
        await pause(1500); _ = shoot(near, "run-1-listening")
        report.check("it thinks", await until(8) { shell.light?.mood == .thinking })
        await pause(700); _ = shoot(near, "run-2-thinking")
        report.check("it works", await until(8) { shell.light?.mood == .working })
        await pause(700); _ = shoot(near, "run-3-working")
        report.check("it asks before it adds to the cart", await until(12) { shell.light?.mood == .asking })
        await pause(700); _ = shoot(near, "run-4-asking")
        deck.open(); await pause(900)
        report.check("opening goes to the question and hides the light", deck.model.page == .card("pilot") && shell.lightWindow == nil)
        backdrop.orderOut(nil)
        await Capture.glass(deck.panel, to: folder.appending(path: "page-3-question.png"))
        // The amber button at the right end of the question.
        for y in stride(from: 100.0, to: 150, by: 6) where registry.liveCard?.live?.opensPage == true { DeckInput(deck: deck).click(at: 570, fromTop: y); await pause(30) }
        report.check("a click on Add to Cart goes on", await until { registry.light?.mood == .working })
        report.check("and it finishes", await until(8) { registry.light?.mood == .done })
        await pause(300)
        await Capture.glass(deck.panel, to: folder.appending(path: "page-4-done.png"))
        deck.close("test")
        report.check("the light leaves when it is over", await until(8) { shell.light == nil && shell.lightWindow == nil })

        registry.uninstall("pilot")
        report.check("Uninstall removes its files and its page", await until { !exists(installed) } && !deck.model.pages.contains(.card("pilot")))
        return report.passed
    }

    private func shoot(_ area: NSRect, _ name: String) -> Data? {
        guard let main = NSScreen.screens.first else { return nil }
        let url = folder.appending(path: name + ".png"), task = Process()
        task.executableURL = URL(filePath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-R\(Int(area.minX)),\(Int(main.frame.maxY - area.maxY)),\(Int(area.width)),\(Int(area.height))", url.path]
        guard (try? task.run()) != nil else { return nil }
        task.waitUntilExit()
        return NSImage(contentsOf: url)?.tiffRepresentation
    }
}
#endif
