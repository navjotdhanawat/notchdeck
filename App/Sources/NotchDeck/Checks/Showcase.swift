import AppKit
import NotchCore
import NotchDesign
import NotchShell
import SwiftUI

/// Films the real deck on a tour of its cards, with made-up data, for the README. `tools/showcase/make.sh`
/// draws the scenes behind it and cuts the film.
struct Showcase {
    let folder: URL
    private static let size = CGSize(width: 960, height: 540)

    func run() async -> Bool {
        let demo = Demo()
        defer { demo.cleanUp() }
        let registry = CardRegistry(cards: CardCatalog.cards(storage: demo.storage, services: demo.services), storedIn: demo.storage)
        registry.startCards()
        for card in ["clipboard", "media", "calendar"] { registry.turnOn(CardID(rawValue: card)) }
        let shell = DeckShell(registry: registry, followsPointer: false)
        shell.start()
        defer { registry.stopCards(); shell.stop() }
        guard let deck = shell.decks.first(where: { $0.model.geometry.hasNotch }) ?? shell.decks.first,
              let main = NSScreen.screens.first, let files = try? demo.makeFiles().dropLast(),
              await until(5, { registry.cards.allSatisfy { registry.phase(of: $0.id) == .running } }) else { return false }
        let input = DeckInput(deck: deck)
        demo.pasteboard.copy(.text("npm run build && npm test")); await pause(850)
        demo.pasteboard.copy(.link(URL(string: "https://developer.apple.com/design")!)); await pause(850)
        demo.pasteboard.copy(.image(Demo.picture(.png))); await pause(850)
        demo.pasteboard.copy(.text("Gate code is on the fridge. Ring twice and wait for Sam to come down.")); await pause(850)

        // Two are there from the start, so Home has something to show.
        _ = input.drag(to: 150); _ = input.drop(Array(files.prefix(2)), at: 150); await pause(900)
        deck.close("showcase")

        let screen = input.screenFrame
        let area = NSRect(x: screen.midX - Self.size.width / 2, y: screen.maxY - Self.size.height, width: Self.size.width, height: Self.size.height)
        let scene = SceneModel(folder: folder)
        let backdrop = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
        backdrop.isReleasedWhenClosed = false
        backdrop.level = NSWindow.Level(rawValue: deck.panel.level.rawValue + 1)
        deck.panel.level = NSWindow.Level(rawValue: deck.panel.level.rawValue + 2)
        backdrop.contentView = NSHostingView(rootView: SceneView(model: scene))
        backdrop.setFrame(area, display: true)
        backdrop.orderFrontRegardless()
        defer { backdrop.close() }
        // The film shows the pointer, so it waits below the picture and then goes back where it was.
        let pointer = CGEvent(source: nil)?.location
        CGWarpMouseCursorPosition(CGPoint(x: area.midX, y: main.frame.maxY - screen.minY - 4))
        defer { if let pointer { CGWarpMouseCursorPosition(pointer) } }
        await pause(600)

        let film = folder.appending(path: "tour.mov")
        try? FileManager.default.removeItem(at: film)
        let task = Process()
        task.executableURL = URL(filePath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-v", "-V", "21", "-R\(Int(area.minX)),\(Int(main.frame.maxY - area.maxY)),\(Int(area.width)),\(Int(area.height))", film.path]
        guard (try? task.run()) != nil else { return false }
        await pause(2500)

        deck.open(.home); await pause(2400)
        scene.name = "clipboard"
        deck.model.show(.card("clipboard")); await pause(2300)
        deck.close("showcase"); scene.name = "agents"; await pause(500)

        let shop = DemoAgent(socket: demo.storage.appending(path: "agents.sock"))
        let prompt = shop.send("UserPromptSubmit", ["prompt": "Fix the checkout total when a coupon is used"])
        // Each message is a program of its own. Arriving after the question, this one would clear it.
        _ = await until(4) { !prompt.isRunning }
        let question = shop.ask("AskUserQuestion", ["questions": [["question": "How should a total below zero show?", "header": "Total", "multiSelect": false, "options": [
            ["label": "As zero", "description": "The customer never sees a negative price"], ["label": "As store credit", "description": "Keeps the rest for next time"],
            ["label": "Refuse the coupon", "description": "Shows why it cannot be used"]]]]])
        let asked = await until(4) { deck.model.look == .below }
        await pause(1300)
        deck.open(.card("agents")); await pause(2300)
        deck.panel.makeKey()
        input.press(.digit(1))
        let answered = await until(4) { !question.isRunning }
        await pause(500)
        deck.close("showcase"); scene.name = "files"; await pause(700)

        _ = input.drag(to: 150); await pause(1500)
        _ = input.drop(Array(files.suffix(2)), at: 150); await pause(2300)
        deck.close("showcase"); scene.name = "home"
        while task.isRunning { await pause(50) }
        return asked && answered && FileManager.default.fileExists(atPath: film.path)
    }
}

@Observable private final class SceneModel {
    static let names = ["home", "clipboard", "agents", "files"]
    let pictures: [String: NSImage]
    var name = "home"
    init(folder: URL) {
        pictures = Dictionary(uniqueKeysWithValues: Self.names.compactMap { name in
            NSImage(contentsOf: folder.appending(path: "scene-\(name).png")).map { (name, $0) }
        })
    }
}

private struct SceneView: View {
    let model: SceneModel
    var body: some View {
        ZStack {
            // The first one stays, or the desktop would shine through while two of them cross-fade.
            ForEach(SceneModel.names, id: \.self) { name in
                if let picture = model.pictures[name] {
                    Image(nsImage: picture).resizable().opacity(name == model.name || name == "home" ? 1 : 0)
                }
            }
        }
        .animation(Motion(reduced: false).swap, value: model.name)
    }
}
