/// What the menu bar item shows: the SMC system power, flagged by the battery's state.
public struct MenuBarStatus: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case normal
        case drainingOnCharger
        case error
    }

    public let title: String
    public let kind: Kind

    public init(title: String, kind: Kind) {
        self.title = title
        self.kind = kind
    }

    public init(systemPower: Result<Double, SMCError>, battery: Result<LiveReading, LiveReadingError>) {
        guard case .success(let watts) = systemPower else {
            self.init(title: "--", kind: .error)
            return
        }
        let kind: Kind = switch battery {
        case .success(let reading): reading.isDrainingOnCharger ? .drainingOnCharger : .normal
        case .failure: .error
        }
        self.init(title: Self.title(watts: watts), kind: kind)
    }

    /// The draw without a unit: one decimal below 10 W, whole watts from 10 W up.
    static func title(watts: Double) -> String {
        PowerFormat.value(watts)
    }
}
