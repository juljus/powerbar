/// Opening PowerBar at login, as the menu presents it.
public enum LoginItem {
    /// Mirrors `SMAppService.Status`, which lives in the app target.
    public enum Status: Sendable, Equatable {
        case enabled
        case notRegistered
        case requiresApproval
    }

    public enum Action: Sendable, Equatable {
        case register
        case unregister
        case openSettings
    }

    public struct Menu: Sendable, Equatable {
        public let title: String
        public let checked: Bool
        public let action: Action
    }

    public static func menu(for status: Status) -> Menu {
        switch status {
        case .enabled: Menu(title: "Open at Login", checked: true, action: .unregister)
        case .notRegistered: Menu(title: "Open at Login", checked: false, action: .register)
        case .requiresApproval: Menu(title: "Open at Login (approve in System Settings)", checked: false, action: .openSettings)
        }
    }

    /// Opening at login is on by default: the first launch turns it on, and later launches respect the user's choice.
    public static func registersOnLaunch(status: Status, firstLaunch: Bool) -> Bool {
        firstLaunch && status == .notRegistered
    }
}
