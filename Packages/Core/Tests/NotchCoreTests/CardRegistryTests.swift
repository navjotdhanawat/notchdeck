import SwiftUI
import Testing
@testable import NotchCore

struct CardRegistryTests {
    @Test func startsCardsThatNeedNoPermission() async {
        let free = FakeCard("free"), guarded = FakeCard("guarded")
        let permission = FakePermission(.notDetermined)
        guarded.requiredPermissions = [permission]
        let registry = CardRegistry(cards: [free, guarded])
        registry.startCards()
        await until { registry.phase(of: "free") == .running }
        #expect(registry.phase(of: "free") == .running)
        #expect(registry.phase(of: "guarded") == .off)
        #expect(registry.isUndecided("guarded"))
        #expect(permission.requests == 0)
    }

    @Test func turningOnAsksOnce() async {
        let card = FakeCard("a"), permission = FakePermission(.notDetermined)
        card.requiredPermissions = [permission]
        let registry = CardRegistry(cards: [card])
        registry.turnOn("a")
        await until { registry.phase(of: "a") == .running }
        #expect(registry.phase(of: "a") == .running)
        #expect(permission.requests == 1)
    }

    @Test func launchNeverAsks() async {
        let card = FakeCard("a"), permission = FakePermission(.notDetermined)
        card.requiredPermissions = [permission]
        var settings = DeckSettings()
        settings.isOn["a"] = true
        let registry = CardRegistry(cards: [card], settings: settings)
        registry.startCards()
        await until { registry.phase(of: "a") != .starting }
        guard case .needsPermission(let need) = registry.phase(of: "a") else { Issue.record("wrong phase"); return }
        #expect(!need.isDenied)
        #expect(permission.requests == 0)
        #expect(card.starts == 0)
    }

    @Test func deniedCardRecoversAndOthersRun() async {
        let card = FakeCard("a"), other = FakeCard("b")
        let permission = FakePermission(.notDetermined, answer: .denied)
        card.requiredPermissions = [permission]
        let registry = CardRegistry(cards: [card, other])
        registry.startCards()
        registry.turnOn("a")
        await until { registry.phase(of: "a") != .starting && registry.phase(of: "b") == .running }
        guard case .needsPermission(let need) = registry.phase(of: "a") else { Issue.record("wrong phase"); return }
        #expect(need.isDenied)
        #expect(registry.phase(of: "b") == .running)
        permission.current = .granted
        registry.recheckPermissions()
        await until { registry.phase(of: "a") == .running }
        #expect(registry.phase(of: "a") == .running)
    }

    @Test func unavailablePermissionDoesNotBlock() async {
        let card = FakeCard("a")
        card.requiredPermissions = [FakePermission(.unavailable)]
        let registry = CardRegistry(cards: [card])
        registry.turnOn("a")
        await until { registry.phase(of: "a") == .running }
        #expect(registry.phase(of: "a") == .running)
    }

    @Test func aFailingCardStaysAloneAndCanRetry() async {
        let bad = FakeCard("bad"), good = FakeCard("good")
        bad.error = Broken()
        let registry = CardRegistry(cards: [bad, good])
        registry.startCards()
        await until { registry.phase(of: "bad") != .starting && registry.phase(of: "good") == .running }
        #expect(registry.phase(of: "bad") == .failed("It broke."))
        #expect(registry.phase(of: "good") == .running)
        #expect(bad.stops == 1)
        bad.error = nil
        registry.retry("bad")
        await until { registry.phase(of: "bad") == .running }
        #expect(registry.phase(of: "bad") == .running)
    }

    @Test func turningOffDuringStartLeavesNothingRunning() async {
        let card = FakeCard("a")
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        card.gate = stream
        let registry = CardRegistry(cards: [card])
        registry.turnOn("a")
        try? await Task.sleep(for: .milliseconds(20))
        registry.turnOff("a")
        #expect(registry.phase(of: "a") == .off)
        let stops = card.stops
        continuation.yield()
        await until { card.stops > stops }
        #expect(card.starts == 1)
        #expect(card.stops > stops)
        #expect(registry.phase(of: "a") == .off)
    }

    @Test func offAndOnAgainDuringStartRunsOnce() async {
        let card = FakeCard("a")
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        card.gate = stream
        let registry = CardRegistry(cards: [card])
        registry.turnOn("a")
        try? await Task.sleep(for: .milliseconds(20))
        registry.turnOff("a")
        card.gate = nil
        registry.turnOn("a")
        continuation.yield()
        await until { registry.phase(of: "a") == .running }
        #expect(registry.phase(of: "a") == .running)
        // Every start but the last was followed by a stop.
        #expect(card.starts <= 2 && card.stops >= card.starts)
    }

    @Test func orderAndChoicesAreSaved() {
        var saved = DeckSettings()
        let registry = CardRegistry(cards: [FakeCard("a"), FakeCard("b"), FakeCard("c")]) { saved = $0 }
        registry.move("c", to: 0)
        registry.turnOff("b")
        #expect(saved.order == ["c", "a", "b"])
        #expect(saved.isOn == ["b": false])
        // A card this version does not know is ignored, a new one goes last.
        saved.order.insert("gone", at: 0)
        let next = CardRegistry(cards: [FakeCard("new"), FakeCard("a"), FakeCard("b"), FakeCard("c")], settings: saved)
        #expect(next.cards.map(\.id) == ["c", "a", "b", "new"])
        #expect(!next.isUndecided("b"))
    }

    @Test func theMostUrgentLiveInfoWins() async {
        let a = FakeCard("a"), b = FakeCard("b"), off = FakeCard("off")
        a.live = LiveInfo(urgency: 1, label: "a")
        b.live = LiveInfo(urgency: 5, label: "b")
        off.live = LiveInfo(urgency: 9, label: "off")
        let registry = CardRegistry(cards: [a, b, off])
        registry.turnOn("a"); registry.turnOn("b")
        await until { registry.runningCards.count == 2 }
        #expect(registry.liveCard?.id == "b")
        b.live = LiveInfo(urgency: 1, label: "b")
        #expect(registry.liveCard?.id == "a")
        a.live = nil; b.live = nil
        #expect(registry.liveCard == nil)
    }
}
