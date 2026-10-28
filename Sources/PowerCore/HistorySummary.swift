import Foundation

public struct LocalDay: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(containing timestamp: Int, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
        self.init(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    public func adding(days: Int, calendar: Calendar) -> LocalDay {
        let start = calendar.date(from: DateComponents(year: year, month: month, day: day))!
        let shifted = calendar.date(byAdding: .day, value: days, to: start)!
        return LocalDay(containing: Int(shifted.timeIntervalSince1970), calendar: calendar)
    }

    public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

public struct Energy: Sendable, Equatable {
    public var wattSeconds: Double
    public var coveredSeconds: Int

    public init(wattSeconds: Double, coveredSeconds: Int) {
        self.wattSeconds = wattSeconds
        self.coveredSeconds = coveredSeconds
    }

    static let zero = Energy(wattSeconds: 0, coveredSeconds: 0)

    public var wattHours: Double { wattSeconds / 3600 }
    /// Mean load over the time the log covers, not over the wall-clock span.
    public var averageWatts: Double { wattSeconds / Double(coveredSeconds) }

    var meanIfCovered: Double? { coveredSeconds > 0 ? averageWatts : nil }

    mutating func add(_ sample: LoadSample) {
        wattSeconds += sample.energyWattSeconds
        coveredSeconds += sample.durationSeconds
    }
}

public struct DayEnergy: Sendable, Equatable {
    public let day: LocalDay
    /// Nil when the log holds no sample for that day.
    public let energy: Energy?
}

/// What the dropdown charts show, computed from load samples at one instant.
public struct HistorySummary: Sendable, Equatable {
    static let bucketSeconds = 600
    static let bucketCount = 24 * 3600 / bucketSeconds
    static let profileDays = 7

    public let today: Energy?
    /// Mean load per 10-minute bucket over the last 24 h, oldest first; nil where the log has no sample.
    public let last24h: [Double?]
    /// Mean load per local hour of day over the last 7 days.
    public let hourProfile: [Double?]
    /// The last 7 local days, oldest first, ending with today.
    public let days: [DayEnergy]

    public init(samples: [LoadSample], now: Int, calendar: Calendar) {
        let byDay = Self.energyByDay(samples, calendar: calendar)
        let todayKey = LocalDay(containing: now, calendar: calendar)
        today = byDay[todayKey]
        let lastBucketStart = now / Self.bucketSeconds * Self.bucketSeconds
        last24h = Self.bucketMeans(
            samples,
            from: lastBucketStart - (Self.bucketCount - 1) * Self.bucketSeconds,
            bucketCount: Self.bucketCount,
            bucketSeconds: Self.bucketSeconds
        )
        let profileStart = now - Self.profileDays * 86_400
        hourProfile = Self.hourOfDayMeans(samples.filter { $0.timestamp >= profileStart }, calendar: calendar)
        days = (0..<Self.profileDays).reversed().map { back in
            let day = todayKey.adding(days: -back, calendar: calendar)
            return DayEnergy(day: day, energy: byDay[day])
        }
    }

    static func energyByDay(_ samples: [LoadSample], calendar: Calendar) -> [LocalDay: Energy] {
        var days: [LocalDay: Energy] = [:]
        for sample in samples {
            days[LocalDay(containing: sample.timestamp, calendar: calendar), default: .zero].add(sample)
        }
        return days
    }

    static func hourOfDayMeans(_ samples: [LoadSample], calendar: Calendar) -> [Double?] {
        var hours = [Energy](repeating: .zero, count: 24)
        for sample in samples {
            let hour = calendar.component(.hour, from: Date(timeIntervalSince1970: TimeInterval(sample.timestamp)))
            hours[hour].add(sample)
        }
        return hours.map(\.meanIfCovered)
    }

    /// Buckets start at `from` (a multiple of `bucketSeconds`); a sample counts in the bucket it starts in.
    static func bucketMeans(_ samples: [LoadSample], from start: Int, bucketCount: Int, bucketSeconds: Int) -> [Double?] {
        var buckets = [Energy](repeating: .zero, count: bucketCount)
        for sample in samples where sample.timestamp >= start {
            let index = (sample.timestamp - start) / bucketSeconds
            guard index < bucketCount else { continue }
            buckets[index].add(sample)
        }
        return buckets.map(\.meanIfCovered)
    }
}
