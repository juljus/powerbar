import Foundation

/// The newest readings within a time window, for the live chart.
public struct RecentSeries: Sendable {
    public struct Point: Sendable, Equatable {
        public let time: Date
        public let watts: Double
    }

    private let window: TimeInterval
    public private(set) var points: [Point] = []

    public init(window: TimeInterval) {
        self.window = window
    }

    public mutating func append(_ watts: Double, at time: Date) {
        points.removeAll { $0.time <= time - window }
        points.append(Point(time: time, watts: watts))
    }
}

/// Splits a series with gaps into runs of consecutive values, so a line never bridges a gap.
public enum LineRuns {
    public struct Point: Sendable, Equatable {
        public let index: Int
        public let value: Double
    }

    public static func split(_ values: [Double?]) -> [[Point]] {
        var runs: [[Point]] = [[]]
        for (index, value) in values.enumerated() {
            if let value {
                runs[runs.count - 1].append(Point(index: index, value: value))
            } else if !runs[runs.count - 1].isEmpty {
                runs.append([])
            }
        }
        return runs.filter { !$0.isEmpty }
    }
}
