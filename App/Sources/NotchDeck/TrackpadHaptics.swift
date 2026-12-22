import AppKit
import NotchDesign

/// Ticks through the trackpad, when there is one that can and a finger is on it. On until turned off.
enum TrackpadHaptics {
    private static let key = "hapticFeedbackIsOff"
    static var isOn: Bool { !UserDefaults.standard.bool(forKey: key) }
    static func set(_ on: Bool) -> Bool { UserDefaults.standard.set(!on, forKey: key); return isOn }

    static func make() -> Haptics {
        Haptics { tick in
            guard isOn else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(tick == .step ? .alignment : .levelChange, performanceTime: .now)
        }
    }
}
