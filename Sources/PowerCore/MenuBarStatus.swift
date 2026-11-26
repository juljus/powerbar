/// What the menu bar item shows: the SMC system power, flagged by the battery's state.
public struct MenuBarStatus: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case normal
        case drainingOnCharger
        /// The SMC read failed, so there is no number.
        case systemPowerError
        /// The battery gauge read failed; the number still stands.
        case batteryError
    }

    public let title: String
    public let kind: Kind

    public init(title: String, kind: Kind) {
        self.title = title
        self.kind = kind
    }

    public init(_ live: Result<LiveReading, SMCError>) {
        guard case .success(let reading) = live else {
            self.init(title: "--", kind: .systemPowerError)
            return
        }
        let kind: Kind = if case .failure = reading.batteryPercent {
            .batteryError
        } else {
            reading.isDrainingOnCharger ? .drainingOnCharger : .normal
        }
        self.init(title: PowerFormat.value(reading.systemWatts), kind: kind)
    }
}
