/// What the gauge says about a charger the SMC sees.
public enum AdapterInfo: Sendable, Equatable {
    case known(Adapter)
    /// The gauge has not published the charger yet.
    case pending
    /// The gauge read failed.
    case unavailable
}

public struct Charger: Sendable, Equatable {
    /// What the charger delivers right now.
    public let inputWatts: Double
    public let adapter: AdapterInfo

    public init(inputWatts: Double, adapter: AdapterInfo) {
        self.inputWatts = inputWatts
        self.adapter = adapter
    }
}

/// The live state: watts from the SMC each second, the rest from the slower battery gauge.
public struct LiveReading: Sendable, Equatable {
    /// The battery gives up more than this while plugged in before it counts as draining.
    static let drainThresholdWatts = 1.0

    public let systemWatts: Double
    /// Positive while the battery charges, negative while it drains.
    public let batteryFlowWatts: Double
    public let batteryPercent: Result<Int, GaugeError>
    /// Nil when unplugged.
    public let charger: Charger?

    public var isDrainingOnCharger: Bool { charger != nil && batteryFlowWatts < -Self.drainThresholdWatts }

    public init(power: PowerSample, gauge: Result<GaugeReading, GaugeError>) {
        systemWatts = power.systemWatts
        batteryFlowWatts = power.batteryFlowWatts
        batteryPercent = gauge.map(\.batteryPercent)
        guard power.chargerConnected else {
            charger = nil
            return
        }
        let adapter: AdapterInfo = switch gauge {
        case .success(let reading): reading.adapter.map(AdapterInfo.known) ?? .pending
        case .failure: .unavailable
        }
        charger = Charger(inputWatts: power.chargerInputWatts, adapter: adapter)
    }
}
