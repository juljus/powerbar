import Foundation
import PowerCore
import ServiceManagement

/// Registers PowerBar itself as a login item through `SMAppService`.
@MainActor
enum LoginItemService {
    private static let launchedBeforeKey = "launchedBefore"

    static var status: LoginItem.Status {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        // The main app reports notFound until its first registration, and register() then succeeds.
        case .notRegistered, .notFound: .notRegistered
        @unknown default: .notRegistered
        }
    }

    /// Turns opening at login on during the very first launch.
    static func applyFirstLaunchDefault() {
        let defaults = UserDefaults.standard
        let firstLaunch = !defaults.bool(forKey: launchedBeforeKey)
        defaults.set(true, forKey: launchedBeforeKey)
        if LoginItem.registersOnLaunch(status: status, firstLaunch: firstLaunch) {
            perform(.register)
        }
    }

    static func perform(_ action: LoginItem.Action) {
        do {
            switch action {
            case .register: try SMAppService.mainApp.register()
            case .unregister: try SMAppService.mainApp.unregister()
            case .openSettings: SMAppService.openSystemSettingsLoginItems()
            }
        } catch {
            NSLog("PowerBar: login item \(action) failed: \(error)")
        }
    }
}
