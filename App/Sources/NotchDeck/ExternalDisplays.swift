import Foundation

/// Whether the deck shows on displays that are plugged in, as a pill. On until the owner turns it off.
enum ExternalDisplays {
    private static let key = "externalDisplaysAreOff"
    static var isOn: Bool { !UserDefaults.standard.bool(forKey: key) }
    static func set(_ on: Bool) -> Bool { UserDefaults.standard.set(!on, forKey: key); return isOn }
}
