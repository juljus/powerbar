/// What the menu bar item shows for a live reading.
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

    public init(live: Result<LiveReading, LiveReadingError>) {
        switch live {
        case .success(let reading):
            self.init(title: Self.title(watts: reading.systemLoadWatts), kind: reading.isDrainingOnCharger ? .drainingOnCharger : .normal)
        case .failure:
            self.init(title: "--", kind: .error)
        }
    }

    /// The draw without a unit: one decimal below 10 W, whole watts from 10 W up.
    static func title(watts: Double) -> String {
        PowerFormat.value(watts)
    }
}
