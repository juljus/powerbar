/// One read of the SMC power keys.
public struct SMCPowerReading: Sendable, Equatable {
    /// Below this the charger counts as unplugged.
    static let chargerPresenceWatts = 0.5

    public let systemWatts: Double
    public let chargerInputWatts: Double
    public let batteryMilliamps: Double
    public let batteryMillivolts: Double

    public init(systemWatts: Double, chargerInputWatts: Double, batteryMilliamps: Double, batteryMillivolts: Double) {
        self.systemWatts = systemWatts
        self.chargerInputWatts = chargerInputWatts
        self.batteryMilliamps = batteryMilliamps
        self.batteryMillivolts = batteryMillivolts
    }

    /// Positive while the battery charges, negative while it drains.
    public var batteryFlowWatts: Double { batteryMilliamps * batteryMillivolts / 1e6 }

    public var chargerConnected: Bool { chargerInputWatts > Self.chargerPresenceWatts }
}

/// The SMC power figures, smoothed.
public struct PowerSample: Sendable, Equatable {
    public let systemWatts: Double
    /// Positive while the battery charges, negative while it drains.
    public let batteryFlowWatts: Double
    public let chargerInputWatts: Double
    /// From the newest reading, so plugging in or out shows without waiting for the mean.
    public let chargerConnected: Bool

    public init(systemWatts: Double, batteryFlowWatts: Double, chargerInputWatts: Double, chargerConnected: Bool) {
        self.systemWatts = systemWatts
        self.batteryFlowWatts = batteryFlowWatts
        self.chargerInputWatts = chargerInputWatts
        self.chargerConnected = chargerConnected
    }
}

/// Averages each watt figure over the last 3 s.
public struct PowerSmoother: Sendable {
    private static let window: Duration = .seconds(3)

    private var system = RollingMean(window: window)
    private var batteryFlow = RollingMean(window: window)
    private var chargerInput = RollingMean(window: window)

    public init() {}

    public mutating func add(_ reading: SMCPowerReading, at now: ContinuousClock.Instant) -> PowerSample {
        PowerSample(
            systemWatts: system.add(reading.systemWatts, at: now),
            batteryFlowWatts: batteryFlow.add(reading.batteryFlowWatts, at: now),
            chargerInputWatts: chargerInput.add(reading.chargerInputWatts, at: now),
            chargerConnected: reading.chargerConnected
        )
    }
}
