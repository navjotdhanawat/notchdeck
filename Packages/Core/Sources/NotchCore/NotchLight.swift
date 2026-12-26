/// How the light around the closed notch looks.
public nonisolated enum LightEffect: String, Codable, CaseIterable, Sendable {
    /// A soft glow that breathes.
    case aurora
    /// A light that runs along the notch's edge.
    case trace
    /// Rings that spread from the notch.
    case ripple
    /// A glow along the edges of the whole display.
    case screenEdge
}

/// What the light is about. Never the only sign: live info says the same with an icon and words.
public nonisolated enum LightMood: CaseIterable, Sendable { case listening, thinking, working, asking, done, failed }

/// How far the pet comes out from behind the notch.
public nonisolated enum PetPose: CaseIterable, Sendable {
    /// Only its eyes.
    case peek
    /// Halfway out, leaning in.
    case listen
    /// Looks up and sways.
    case think
    /// Hops, with happy eyes.
    case cheer
    /// Nods: it understood a no.
    case nod
}

/// Light around the closed notch, for a card that works while the owner looks elsewhere.
public nonisolated struct NotchLight: Equatable, Sendable {
    public let effect: LightEffect
    public let mood: LightMood
    public init(_ effect: LightEffect, _ mood: LightMood) {
        self.effect = effect
        self.mood = mood
    }
}
