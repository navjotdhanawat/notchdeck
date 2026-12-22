import Testing
@testable import NotchServices

/// Reads only: the owner's volume and brightness stay as they are.
struct LevelsTests {
    @Test func levelsAreInRange() {
        if let volume = SystemVolume().volume { #expect((0...1).contains(volume.level) && !volume.device.isEmpty) }
        if let level = SystemBrightness().level { #expect((0...1).contains(level)) }
    }

    @Test func withoutThePrivateCallsThereIsNoBrightness() {
        let brightness = SystemBrightness(framework: "/nowhere")
        #expect(brightness.level == nil)
        brightness.setLevel(1)
        brightness.startWatching {}
        brightness.stopWatching()
    }

    @Test func watchingStartsAndStopsCleanly() async throws {
        let volume = SystemVolume(), brightness = SystemBrightness()
        for _ in 0..<20 {
            volume.startWatching {}; brightness.startWatching {}
            volume.stopWatching(); brightness.stopWatching()
        }
        try await Task.sleep(for: .milliseconds(50))
    }
}
