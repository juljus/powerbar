/// System load held constant from `timestamp` for `durationSeconds`.
public struct LoadSample: Sendable, Equatable {
    public let timestamp: Int
    public let durationSeconds: Int
    public let watts: Double

    public init(timestamp: Int, durationSeconds: Int, watts: Double) {
        self.timestamp = timestamp
        self.durationSeconds = durationSeconds
        self.watts = watts
    }

    public var energyWattSeconds: Double { watts * Double(durationSeconds) }
}

public enum LoadSeries {
    /// The newest row has no successor; the powerlog samples about once a minute.
    static let lastSampleSeconds = 60
    /// Longer gaps mean the log was not written (shutdown), not that the load held.
    static let maxSampleSeconds = 120

    /// Sorted rows, one per timestamp; on a duplicate the later source wins.
    public static func merge(_ sources: [[BatteryRow]]) -> [BatteryRow] {
        var byTimestamp: [Int: BatteryRow] = [:]
        for row in sources.joined() {
            byTimestamp[row.timestamp] = row
        }
        return byTimestamp.values.sorted { $0.timestamp < $1.timestamp }
    }

    /// `rows` must be sorted with unique timestamps, as `merge` returns them.
    /// Rows with negative load are plug-in transients and are dropped.
    public static func samples(_ rows: [BatteryRow]) -> [LoadSample] {
        rows.indices.compactMap { i in
            let row = rows[i]
            let load = row.systemLoadWatts
            guard load >= 0 else { return nil }
            let gap = i + 1 < rows.count ? rows[i + 1].timestamp - row.timestamp : lastSampleSeconds
            return LoadSample(timestamp: row.timestamp, durationSeconds: min(gap, maxSampleSeconds), watts: load)
        }
    }
}
