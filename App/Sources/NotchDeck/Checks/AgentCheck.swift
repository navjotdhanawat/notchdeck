import AppKit
import NotchCore
import NotchServices
import NotchShell

/// Shows a deck that listens at `folder/agents.sock` and clicks Allow on whatever a real agent asks.
/// The script that starts the agent points its hooks there with NOTCHDECK_SOCKET.
struct AgentCheck {
    let folder: URL
    let seconds: Double

    func run() async -> Bool {
        let demo = Demo()
        defer { demo.cleanUp() }
        let registry = CardRegistry(cards: CardCatalog.cards(storage: folder, services: demo.services), storedIn: demo.storage)
        registry.startCards()
        let shell = DeckShell(registry: registry, followsPointer: false)
        shell.start()
        defer { registry.stopCards(); shell.stop() }
        guard let deck = shell.decks.first, await until(5, { registry.phase(of: "agents") == .running }) else { print("FAIL the card does not run"); return false }
        print("READY")
        let input = DeckInput(deck: deck), end = ContinuousClock.now + .seconds(seconds)
        var said = "", answered = 0
        while ContinuousClock.now < end {
            let live = registry.liveCard?.id == "agents" ? registry.liveCard?.live?.label ?? "" : ""
            if live != said { said = live; print("NOTCH", live.isEmpty ? "(nothing)" : live) }
            if let card = registry.runningCards.first(where: { $0.id == "agents" }), card.badge > 0 {
                deck.open()
                await pause(900)
                Capture.save(deck.panel, to: folder.appending(path: "asked-\(answered).png"))
                input.click(at: 590, fromTop: 251)
                let gone = await until(3) { card.badge == 0 }
                print(gone ? "PASS" : "FAIL", "Allow was clicked and the question is gone")
                answered += 1
                await pause(700)
                Capture.save(deck.panel, to: folder.appending(path: "after-\(answered).png"))
                deck.close("check")
                if !gone { return false }
            }
            await pause(40)
        }
        return answered > 0
    }
}
