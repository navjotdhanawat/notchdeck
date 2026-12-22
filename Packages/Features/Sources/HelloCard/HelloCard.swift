// A sample that proves a card needs nothing from the shell. Release builds leave it out.
#if DEBUG
import NotchCore
import NotchDesign
import SwiftUI

@Observable
public final class HelloCard: NotchCard {
    public let id: CardID = "hello"
    public let title = "Hello"
    public let summary = "Says hello."
    public let icon = "hand.wave.fill"
    public let accent = Accent.stone.color
    public let pageSize = CGSize(width: 420, height: 136)

    private(set) var greetings = 0
    private(set) var isRunning = false

    public init() {}

    public func start() async throws { isRunning = true }
    public func stop() { isRunning = false }

    func greet() { greetings += 1 }

    public func expanded(_ placement: CardPlacement) -> some View {
        CardStateView(
            CardMessage(icon: icon, title: "Hello",
                        detail: greetings == 0 ? "This card proves the deck is easy to extend." : "Waved \(greetings) times.",
                        action: "Wave"),
            accent: accent) { self.greet() }
    }
}
#endif
