import NotchCore
import NotchServices
import Testing
@testable import LevelsCard

final class FakeVolume: VolumeControlling {
    var volume: Volume? = Volume(level: 0.5, isMuted: false, device: "Speakers")
    var changed: (() -> Void)?
    func setLevel(_ level: Double) { volume?.level = level; changed?() }
    func setMuted(_ muted: Bool) { volume?.isMuted = muted; changed?() }
    func startWatching(_ changed: @escaping () -> Void) { self.changed = changed }
    func stopWatching() { changed = nil }
}
final class FakeBrightness: BrightnessControlling {
    var level: Double? = 0.5
    var changed: (() -> Void)?
    func setLevel(_ level: Double) { self.level = level; changed?() }
    func startWatching(_ changed: @escaping () -> Void) { self.changed = changed }
    func stopWatching() { changed = nil }
}

struct LevelsCardTests {
    let volume = FakeVolume(), brightness = FakeBrightness()

    @Test func aVolumeChangeShowsBriefly() async throws {
        let card = LevelsCard(volume: volume, brightness: brightness, showFor: .milliseconds(60))
        try await card.start()
        #expect(card.live == nil)
        volume.setLevel(0.56)
        #expect(card.live == LiveInfo(style: .below, urgency: 100, label: "volume 56 percent"))
        volume.setMuted(true)
        #expect(card.live?.label == "muted")
        for _ in 0..<200 where card.live != nil { try await Task.sleep(for: .milliseconds(5)) }
        #expect(card.live == nil)
        card.stop()
        #expect(volume.changed == nil && brightness.changed == nil)
    }

    @Test func otherSpeakersAreNotAVolumeChange() async throws {
        let card = LevelsCard(volume: volume, brightness: brightness)
        try await card.start()
        volume.volume = Volume(level: 0.2, isMuted: false, device: "Headphones")
        volume.changed?()
        #expect(card.live == nil)
        #expect(card.volume?.device == "Headphones")
        volume.volume = nil
        volume.changed?()
        #expect(card.volume == nil && card.live == nil)
        card.stop()
    }

    @Test func theSlidersDoNotOpenTheRow() async throws {
        let card = LevelsCard(volume: volume, brightness: brightness)
        try await card.start()
        volume.volume?.isMuted = true; volume.changed?()
        let other = LevelsCard(volume: volume, brightness: brightness)
        try await other.start()
        other.setVolume(0.9)
        other.setBrightness(0.1)
        #expect(volume.volume == Volume(level: 0.9, isMuted: false, device: "Speakers"))
        #expect(brightness.level == 0.1)
        #expect(other.live == nil)
        card.stop(); other.stop()
    }

    @Test func aBrightnessKeyShowsButDriftDoesNot() {
        let start = ContinuousClock.now
        var key = StepDetector()
        _ = key.isStep(0.5, at: start)
        // A key press ramps over a few callbacks, long after the last change.
        let early = key.isStep(0.52, at: start + .seconds(60))
        let arrived = key.isStep(0.5625, at: start + .seconds(60) + .milliseconds(80))
        #expect(!early && arrived)

        var drift = StepDetector()
        _ = drift.isStep(0.5, at: start)
        let found = (1...100).contains { drift.isStep(0.5 + Double($0) * 0.003, at: start + .milliseconds($0 * 100)) }
        #expect(!found)
    }

    @Test func withoutBrightnessThereIsOnlyVolume() async throws {
        brightness.level = nil
        let card = LevelsCard(volume: volume, brightness: brightness)
        try await card.start()
        #expect(card.brightness == nil && card.volume != nil)
        card.stop()
    }
}
