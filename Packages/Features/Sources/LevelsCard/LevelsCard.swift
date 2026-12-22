import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

/// Volume and brightness: a short row under the notch after a change, and sliders on a page.
@Observable
public final class LevelsCard: NotchCard {
    enum Change: Equatable { case volume, brightness }

    public let id: CardID = "levels"
    public let title = "Volume & Brightness"
    public let summary = "Shows volume and brightness under the notch when they change."
    public let icon = "slider.horizontal.3"
    public let accent = Accent.stone.color
    public var pageSize: CGSize { CGSize(width: 420, height: volume != nil && brightness != nil ? 152 : 136) }
    public var live: LiveInfo? {
        switch shown {
        case .volume: volume.map { LiveInfo(style: .below, urgency: 100, label: $0.isMuted ? "muted" : "volume \(Self.percent($0.level))") }
        case .brightness: brightness.map { LiveInfo(style: .below, urgency: 100, label: "brightness \(Self.percent($0))") }
        case nil: nil
        }
    }

    private(set) var volume: Volume?
    private(set) var brightness: Double?
    /// What just changed, for a moment.
    private(set) var shown: Change?

    private let volumeControl: any VolumeControlling
    private let brightnessControl: any BrightnessControlling
    private let showFor: Duration
    @ObservationIgnored private var steps = StepDetector()
    @ObservationIgnored private var hiding: Task<Void, Never>?
    /// The sliders move the levels themselves, so their changes need no row.
    @ObservationIgnored private var ownChangeUntil = ContinuousClock.now

    public init(volume: any VolumeControlling, brightness: any BrightnessControlling, showFor: Duration = .milliseconds(1500)) {
        volumeControl = volume
        brightnessControl = brightness
        self.showFor = showFor
    }

    public func start() async throws {
        volume = volumeControl.volume
        brightness = brightnessControl.level
        steps = StepDetector()
        if let brightness { _ = steps.isStep(brightness, at: .now) }
        volumeControl.startWatching { [weak self] in self?.volumeChanged() }
        brightnessControl.startWatching { [weak self] in self?.brightnessChanged() }
    }

    public func stop() {
        volumeControl.stopWatching()
        brightnessControl.stopWatching()
        hiding?.cancel()
        shown = nil
        volume = nil
        brightness = nil
    }

    private func volumeChanged() {
        let next = volumeControl.volume, before = volume
        guard next != before else { return }
        volume = next
        // Headphones that connect bring their own volume. That is not a change of volume.
        if let next, let before, next.device == before.device { show(.volume) }
    }

    private func brightnessChanged() {
        let next = brightnessControl.level
        guard next != brightness else { return }
        let before = brightness
        brightness = next
        if let next, before != nil, steps.isStep(next, at: .now) || shown == .brightness { show(.brightness) }
    }

    private func show(_ change: Change) {
        guard ContinuousClock.now > ownChangeUntil else { return }
        shown = change
        hiding?.cancel()
        hiding = Task { [weak self, showFor] in
            try? await Task.sleep(for: showFor)
            if !Task.isCancelled { self?.shown = nil }
        }
    }

    // MARK: Sliders

    func setVolume(_ level: Double) {
        ownChangeUntil = .now + .milliseconds(600)
        volume?.level = level
        volumeControl.setLevel(level)
        if volume?.isMuted == true, level > 0 { setMuted(false) }
    }

    func setMuted(_ muted: Bool) {
        ownChangeUntil = .now + .milliseconds(600)
        volume?.isMuted = muted
        volumeControl.setMuted(muted)
    }

    func setBrightness(_ level: Double) {
        ownChangeUntil = .now + .milliseconds(600)
        brightness = level
        brightnessControl.setLevel(level)
    }

    nonisolated static func percent(_ level: Double) -> String { "\(Int((level * 100).rounded())) percent" }

    // MARK: Views

    public func expanded(_ placement: CardPlacement) -> some View { LevelsPage(card: self) }
    @ViewBuilder public func compact(_ slot: CompactSlot) -> some View { if slot == .below { LevelsRow(card: self) } }
}

/// Tells a press of a brightness key from the slow drift of automatic brightness, which would
/// otherwise open the row whenever a cloud passes. A key moves a sixteenth in a blink.
nonisolated struct StepDetector {
    private var recent: [(level: Double, time: ContinuousClock.Instant)] = []

    mutating func isStep(_ level: Double, at time: ContinuousClock.Instant) -> Bool {
        // The last level before the window is where a sudden change started from.
        while recent.count > 1, time - recent[1].time > .milliseconds(300) { recent.removeFirst() }
        defer { recent.append((level, time)) }
        guard let start = recent.first else { return false }
        return abs(level - start.level) >= 0.04 && (recent.count == 1 || time - recent[1].time <= .milliseconds(300))
    }
}
