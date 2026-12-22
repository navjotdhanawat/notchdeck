import ServiceManagement

/// Opening the app at login. macOS keeps the choice, so there is nothing to save here.
public enum LoginItem {
    public static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// - Returns: the state afterwards, which stays the same when macOS refuses.
    public static func set(_ on: Bool) -> Bool {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { NSLog("Open at login: \(error.localizedDescription)") }
        // Turned off by hand in System Settings: only the owner can turn it on again there.
        if on, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        return isOn
    }
}
