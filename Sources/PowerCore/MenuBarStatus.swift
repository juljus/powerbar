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
            self.init(title: PowerFormat.watts(reading.systemLoadWatts), kind: reading.isDrainingOnCharger ? .drainingOnCharger : .normal)
        case .failure:
            self.init(title: "--", kind: .error)
        }
    }
}
