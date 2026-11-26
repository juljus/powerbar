import Foundation

public struct LocalDay: Hashable, Sendable {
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
}

/// Energy of at least one sample, so `coveredSeconds` is positive.
public struct Energy: Sendable, Equatable {
    public private(set) var wattSeconds: Double
    public private(set) var coveredSeconds: Int

    init(wattSeconds: Double, coveredSeconds: Int) {
        self.wattSeconds = wattSeconds
        self.coveredSeconds = coveredSeconds
    }

    public var wattHours: Double { wattSeconds / 3600 }
    /// Mean load over the time the log covers, not over the wall-clock span.
    public var averageWatts: Double { wattSeconds / Double(coveredSeconds) }

    /// Starts `energy` at `sample` or adds `sample` to it.
    static func accumulate(_ energy: inout Energy?, _ sample: LoadSample) {
        guard var sum = energy else {
            energy = Energy(wattSeconds: sample.energyWattSeconds, coveredSeconds: sample.durationSeconds)
            return
        }
        sum.wattSeconds += sample.energyWattSeconds
        sum.coveredSeconds += sample.durationSeconds
        energy = sum
    }
}

public struct DayEnergy: Sendable, Equatable {
    public let day: LocalDay
    /// Nil when the log holds no sample for that day.
    public let energy: Energy?
}

/// What the dropdown charts show, computed from load samples at one instant.
public struct HistorySummary: Sendable, Equatable {
    public static let bucketSeconds = 600
    static let bucketCount = 24 * 3600 / bucketSeconds
    static let profileDays = 7

    /// Local hour of `now`, the instant the summary describes.
    public let currentHour: Int
    public let today: Energy?
    /// Mean load per 10-minute bucket over the last 24 h, oldest first; nil where the log has no sample.
    public let last24h: [Double?]
    /// Unix time the first `last24h` bucket starts.
    public let last24hStart: Int
    /// Mean load per local hour of day over the last 7 days.
    public let hourProfile: [Double?]
    /// The last 7 local days, oldest first, ending with today.
    public let days: [DayEnergy]

    public init(samples: [LoadSample], now: Int, calendar: Calendar) {
        let byDay = Self.energyByDay(samples, calendar: calendar)
        let todayKey = LocalDay(containing: now, calendar: calendar)
        today = byDay[todayKey]
        currentHour = calendar.component(.hour, from: Date(timeIntervalSince1970: TimeInterval(now)))
        let lastBucketStart = now / Self.bucketSeconds * Self.bucketSeconds
        last24hStart = lastBucketStart - (Self.bucketCount - 1) * Self.bucketSeconds
        last24h = Self.bucketMeans(
            samples,
            from: last24hStart,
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
            Energy.accumulate(&days[LocalDay(containing: sample.timestamp, calendar: calendar)], sample)
        }
        return days
    }

    static func hourOfDayMeans(_ samples: [LoadSample], calendar: Calendar) -> [Double?] {
        var hours = [Energy?](repeating: nil, count: 24)
        for sample in samples {
            let hour = calendar.component(.hour, from: Date(timeIntervalSince1970: TimeInterval(sample.timestamp)))
            Energy.accumulate(&hours[hour], sample)
        }
        return hours.map { $0?.averageWatts }
    }

    /// Buckets start at `from` (a multiple of `bucketSeconds`); a sample counts in the bucket it starts in.
    static func bucketMeans(_ samples: [LoadSample], from start: Int, bucketCount: Int, bucketSeconds: Int) -> [Double?] {
        var buckets = [Energy?](repeating: nil, count: bucketCount)
        for sample in samples where sample.timestamp >= start {
            let index = (sample.timestamp - start) / bucketSeconds
            guard index < bucketCount else { continue }
            Energy.accumulate(&buckets[index], sample)
        }
        return buckets.map { $0?.averageWatts }
    }
}
