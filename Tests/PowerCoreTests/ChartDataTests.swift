import Foundation
import Testing
@testable import PowerCore

@Suite struct RecentSeriesTests {
    private let start = Date(timeIntervalSince1970: 1_000)

    @Test func keepsOnlyPointsInsideTheWindow() {
        var series = RecentSeries(window: 120)
        series.append(1, at: start)
        series.append(2, at: start + 60)
        series.append(3, at: start + 121)
        #expect(series.points == [RecentSeries.Point(time: start + 60, watts: 2), RecentSeries.Point(time: start + 121, watts: 3)])
    }

    /// After a sleep the stale points go at once, so the chart never stretches a line across the gap.
    @Test func aLongGapLeavesOnlyTheNewPoint() {
        var series = RecentSeries(window: 120)
        series.append(1, at: start)
        series.append(2, at: start + 3_600)
        #expect(series.points.map(\.watts) == [2])
    }
}

@Suite struct LineRunsTests {
    @Test func splitsAtGapsAndKeepsIndices() {
        let runs = LineRuns.split([nil, 1, 2, nil, nil, 3, nil])
        #expect(runs == [[.init(index: 1, value: 1), .init(index: 2, value: 2)], [.init(index: 5, value: 3)]])
    }

    @Test func noValuesNoRuns() {
        #expect(LineRuns.split([nil, nil]).isEmpty)
    }
}
