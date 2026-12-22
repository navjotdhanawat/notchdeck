import AppKit
import NotchCore
import NotchServices
import NotchShell

/// Uses every card for a long time with made-up data and watches memory. Its deck is invisible,
/// ignores the mouse and never takes the keyboard, so the Mac can be used meanwhile.
struct Soak {
    let minutes: Double

    func run() async -> Bool {
        let demo = Demo()
        defer { demo.cleanUp() }
        demo.permission.change(to: .granted)
        demo.calendarPermission.change(to: .granted)
        demo.player.status = .granted
        let registry = CardRegistry(cards: CardCatalog.cards(storage: demo.storage, services: demo.services), storedIn: demo.storage)
        registry.startCards()
        for card in registry.cards { registry.turnOn(card.id) }
        let shell = DeckShell(registry: registry, followsPointer: false)
        shell.start()
        defer { registry.stopCards(); shell.stop() }
        guard let deck = shell.decks.first, let files = try? demo.makeFiles() else { return false }
        deck.panel.alphaValue = 0
        deck.panel.ignoresMouseEvents = true
        _ = await until(5) { registry.cards.allSatisfy { registry.phase(of: $0.id) == .running } }
        let input = DeckInput(deck: deck), picture = Demo.picture(.png)
        _ = input.drag(to: 150)
        _ = input.drop(files, at: 150)

        let clock = ContinuousClock(), begin = clock.now
        var round = 0, readings: [Reading] = [], minute = Reading(), nextReading = begin + .seconds(60)
        while clock.now - begin < .seconds(minutes * 60) {
            round += 1
            demo.pasteboard.copy(round.isMultiple(of: 10) ? .image(picture + Data("\(round)".utf8)) : .text("Clip number \(round)"))
            demo.volume.setLevel(Double(round % 16) / 16)
            demo.player.song?.isPlaying = round.isMultiple(of: 2)
            demo.player.song?.trackID = "\(round)"
            demo.player.announce(.changed)
            for page in deck.model.pages {
                deck.open()
                deck.model.show(page)
                await pause(250)
            }
            deck.close("soak")
            await pause(900)
            minute.lower(to: Reading(footprint: Self.footprint, heap: Self.heap))
            if clock.now >= nextReading {
                nextReading = nextReading + .seconds(60)
                readings.append(minute)
                print(String(format: "minute %d, round %d: lowest %.1f MB, heap %.1f MB", readings.count, round, minute.footprint, minute.heap))
                minute = Reading()
            }
        }
        if readings.isEmpty { readings.append(minute) }
        // One reading swings by 20 MB with what is being drawn, so this compares the lowest values of
        // two stretches. The clipboard fills up to 200 at first, so growth counts from the middle.
        let span = max(1, readings.count / 6), half = readings.count / 2
        let middle = Reading(lowestOf: readings[half..<min(half + span, readings.count)]), end = Reading(lowestOf: readings.suffix(span))
        print(String(format: "%d rounds. Middle %.1f MB, heap %.1f MB. End %.1f MB, heap %.1f MB.", round, middle.footprint, middle.heap, end.footprint, end.heap))
        let healthy = registry.cards.allSatisfy { registry.phase(of: $0.id) == .running }
        let passed = healthy && end.footprint < middle.footprint + 5 && end.heap < middle.heap + 1
        print(passed ? "PASS" : "FAIL", "no memory growth and every card still runs")
        return passed
    }

    private struct Reading {
        var footprint = Double.infinity, heap = Double.infinity

        init(footprint: Double = .infinity, heap: Double = .infinity) { (self.footprint, self.heap) = (footprint, heap) }
        init(lowestOf readings: some Sequence<Reading>) { for reading in readings { lower(to: reading) } }

        mutating func lower(to other: Reading) {
            footprint = min(footprint, other.footprint)
            heap = min(heap, other.heap)
        }
    }

    /// What the app itself holds, in megabytes, without the system's drawing buffers.
    private static var heap: Double {
        var statistics = malloc_statistics_t()
        malloc_zone_statistics(nil, &statistics)
        return Double(statistics.size_in_use) / 1_048_576
    }

    /// The number Activity Monitor shows, in megabytes.
    private static var footprint: Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
