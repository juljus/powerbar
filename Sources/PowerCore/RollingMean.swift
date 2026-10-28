/// Mean of the samples taken within `window` of the newest one.
public struct RollingMean: Sendable {
    private let window: Duration
    private var samples: [(at: ContinuousClock.Instant, value: Double)] = []

    public init(window: Duration) {
        self.window = window
    }

    /// Adds `value` taken at `now` and returns the mean over `(now - window, now]`.
    public mutating func add(_ value: Double, at now: ContinuousClock.Instant) -> Double {
        let cutoff = now.advanced(by: .zero - window)
        samples.removeAll { $0.at <= cutoff }
        samples.append((now, value))
        return samples.reduce(0) { $0 + $1.value } / Double(samples.count)
    }
}
