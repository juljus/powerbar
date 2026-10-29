/// Retries once right after a failure, then waits `backoff` between attempts until one succeeds.
public struct RetryGate: Sendable {
    private let backoff: Duration
    private var consecutiveFailures = 0
    private var lastFailure: ContinuousClock.Instant?

    public init(backoff: Duration) {
        self.backoff = backoff
    }

    public func allows(at now: ContinuousClock.Instant) -> Bool {
        guard consecutiveFailures >= 2, let lastFailure else { return true }
        return now >= lastFailure.advanced(by: backoff)
    }

    public mutating func failed(at now: ContinuousClock.Instant) {
        consecutiveFailures += 1
        lastFailure = now
    }

    public mutating func succeeded() {
        consecutiveFailures = 0
        lastFailure = nil
    }
}
