import AppKit
import Testing
@testable import NotchServices

struct ScriptedPlayerTests {
    /// Built by hand, so check the shape macOS documents for "raw data of artwork 1 of current track".
    @Test func namesThingsTheWayAppleScriptDoes() {
        let events = AppleEvents(pid: 1)
        let picture = events.property("pRaw", of: events.first("cArt", of: events.property("pTrk")))
        func part(_ thing: NSAppleEventDescriptor?, _ key: String) -> NSAppleEventDescriptor? {
            thing?.coerce(toDescriptorType: AppleEvents.code("reco"))?.forKeyword(AppleEvents.code(key))
        }
        #expect(picture.descriptorType == AppleEvents.code("obj "))
        #expect(part(picture, "seld")?.typeCodeValue == AppleEvents.code("pRaw"))
        let first = part(picture, "from")
        #expect(part(first, "want")?.typeCodeValue == AppleEvents.code("cArt"))
        #expect(part(first, "form")?.enumCodeValue == AppleEvents.code("indx"))
        #expect(part(first, "seld")?.int32Value == 1)
        #expect(part(part(first, "from"), "seld")?.typeCodeValue == AppleEvents.code("pTrk"))
    }

    @Test func aPlayerThatIsNotOpenIsNeverStarted() async throws {
        let player = ScriptedPlayer(.spotify)
        try #require(!player.isRunning)
        #expect(await player.access(asking: true) == .unavailable)
        #expect(try await player.nowPlaying() == nil)
        await #expect(throws: AppleEvents.Failure.self) { try await player.perform(.playPause) }
        #expect(!player.isRunning)
    }

    @Test(arguments: [("https://i.scdn.co/image/abc", true), ("https://image-cdn.spotifycdn.com/a", true), ("http://i.scdn.co/a", false),
                      ("https://evil-scdn.co/a", false), ("https://scdn.co.evil.com/a", false), ("file:///etc/passwd", false)])
    func artworkComesOnlyFromSpotify(address: String, allowed: Bool) {
        #expect(ScriptedPlayer.isAllowedArtwork(URL(string: address)!) == allowed)
    }
}
