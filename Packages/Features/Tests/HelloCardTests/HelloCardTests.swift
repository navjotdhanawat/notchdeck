import NotchCore
import SwiftUI
import Testing
@testable import HelloCard

struct HelloCardTests {
    /// Uses the card only the way the shell does, through `NotchCard`.
    @Test func livesThroughTheProtocolAlone() async throws {
        let hello = HelloCard()
        let card: any NotchCard = hello
        #expect(card.requiredPermissions.isEmpty)
        try await card.start()
        #expect(hello.isRunning)
        let host = NSHostingView(rootView: AnyView(erasing: card.expanded(.page)))
        #expect(host.fittingSize.height > 0)
        hello.greet()
        #expect(hello.greetings == 1)
        card.stop()
        card.stop()
        #expect(!hello.isRunning)
    }
}
