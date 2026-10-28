/// What the menu bar item shows: the SMC system power, flagged by the battery's state.
public struct MenuBarStatus: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case normal
        case drainingOnCharger
        /// The SMC read failed, so there is no number.
        case systemPowerError
        /// The battery read failed; the number still stands.
        case batteryError
    }

    public let title: String
    public let kind: Kind

    public init(title: String, kind: Kind) {
        self.title = title
        self.kind = kind
    }

    public init(systemPower: Result<Double, SMCError>, battery: Result<LiveReading, LiveReadingError>) {
        guard case .success(let watts) = systemPower else {
            self.init(title: "--", kind: .systemPowerError)
            return
        }
        let kind: Kind = switch battery {
        case .success(let reading): reading.isDrainingOnCharger ? .drainingOnCharger : .normal
        case .failure: .batteryError
        }
        self.init(title: PowerFormat.value(watts), kind: kind)
    }
}
