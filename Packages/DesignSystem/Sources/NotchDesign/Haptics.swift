import SwiftUI

/// A tick under the finger that is moving something on the trackpad. Never for news the owner did not cause.
public final class Haptics {
    public enum Tick: Sendable {
        /// The deck opened, a page turned, or a drag reached another target.
        case step
        /// A slider reached its end.
        case end
        /// Something was dropped where it belongs.
        case drop
    }

    public static let none = Haptics { _ in }
    private let perform: (Tick) -> Void
    public init(_ perform: @escaping (Tick) -> Void) { self.perform = perform }
    public func callAsFunction(_ tick: Tick) { perform(tick) }
}

public extension EnvironmentValues {
    @Entry var haptics = Haptics.none
}
