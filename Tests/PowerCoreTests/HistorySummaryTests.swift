import Foundation
import Testing
@testable import PowerCore

private let tallinn: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Tallinn")!
    return calendar
}()

/// 2026-10-28 00:00 in Tallinn (UTC+2).
private let midnight = 1_793_138_400

private func sample(_ t: Int, _ watts: Double, _ seconds: Int = 60) -> LoadSample {
    LoadSample(timestamp: t, durationSeconds: seconds, watts: watts)
}

@Suite struct LocalDayTests {
    @Test func dayFollowsLocalTimeZone() {
        let before = LocalDay(containing: midnight - 1, calendar: tallinn)
        let after = LocalDay(containing: midnight, calendar: tallinn)
        #expect(before == LocalDay(year: 2026, month: 10, day: 27))
        #expect(after == LocalDay(year: 2026, month: 10, day: 28))
    }

    @Test func addingDaysCrossesMonths() {
        #expect(LocalDay(year: 2026, month: 11, day: 2).adding(days: -6, calendar: tallinn) == LocalDay(year: 2026, month: 10, day: 27))
    }

    @Test func addingDaysCrossesTheDaylightSavingChange() {
        #expect(LocalDay(year: 2026, month: 10, day: 26).adding(days: -1, calendar: tallinn) == LocalDay(year: 2026, month: 10, day: 25))
        #expect(LocalDay(year: 2026, month: 10, day: 25).adding(days: 1, calendar: tallinn) == LocalDay(year: 2026, month: 10, day: 26))
    }
}

@Suite struct HistorySummaryTests {
    @Test func energyByDayAssignsEachSampleToItsStartDay() {
        let samples = [sample(midnight - 60, 10, 120), sample(midnight + 60, 20), sample(midnight + 120, 40)]
        let days = HistorySummary.energyByDay(samples, calendar: tallinn)
        let yesterday = days[LocalDay(year: 2026, month: 10, day: 27)]
        let today = days[LocalDay(year: 2026, month: 10, day: 28)]
        #expect(yesterday == Energy(wattSeconds: 1200, coveredSeconds: 120))
        #expect(today == Energy(wattSeconds: 3600, coveredSeconds: 120))
        #expect(today?.wattHours == 1)
        #expect(today?.averageWatts == 30)
    }

    @Test func daylightSavingEndGivesA25HourDayAndHourThreeTwice() {
        // 2026-10-25 in Tallinn: 04:00 EEST falls back to 03:00 EET.
        let dayStart = 1_792_875_600
        let secondHourThree = (dayStart + 4 * 3600)..<(dayStart + 5 * 3600)
        let samples = stride(from: dayStart, to: dayStart + 25 * 3600, by: 120).map {
            sample($0, secondHourThree.contains($0) ? 30 : 10, 120)
        }
        let days = HistorySummary.energyByDay(samples, calendar: tallinn)
        #expect(days.count == 1)
        #expect(days[LocalDay(year: 2026, month: 10, day: 25)]?.coveredSeconds == 25 * 3600)
        let profile = HistorySummary.hourOfDayMeans(samples, calendar: tallinn)
        #expect(profile[3] == 20)
        #expect(profile[4] == 10)
    }

    @Test func hourOfDayMeansAreTimeWeightedAndEmptyHoursAreNil() {
        let samples = [sample(midnight, 10, 60), sample(midnight + 60, 40, 120), sample(midnight - 86_400 + 3 * 3600, 5)]
        let profile = HistorySummary.hourOfDayMeans(samples, calendar: tallinn)
        #expect(profile.count == 24)
        #expect(profile[0] == 30)
        #expect(profile[3] == 5)
        #expect(profile[1] == nil)
    }

    @Test func bucketMeansAlignToBucketStartAndLeaveGapsNil() {
        let samples = [sample(1200, 10, 60), sample(1260, 20, 180), sample(2400, 7), sample(3600, 99)]
        let means = HistorySummary.bucketMeans(samples, from: 1200, bucketCount: 3, bucketSeconds: 600)
        #expect(means == [17.5, nil, 7])
    }

    @Test func summaryWindowsEndAtNow() throws {
        let now = midnight + 12 * 3600 + 30
        let eightDaysAgo = midnight - 8 * 86_400 + 12 * 3600
        let samples = [sample(eightDaysAgo, 1000), sample(midnight - 3600, 10), sample(midnight + 3600, 20), sample(now - 30, 30)]
        let summary = HistorySummary(samples: samples, now: now, calendar: tallinn)

        #expect(summary.today == Energy(wattSeconds: 20 * 60 + 30 * 60, coveredSeconds: 120))

        #expect(summary.last24h.count == 144)
        #expect(summary.last24hStart == midnight + 12 * 3600 - 143 * 600)
        #expect(summary.last24h.last == 30)
        #expect(summary.last24h[0] == nil)
        #expect(summary.last24h.compactMap { $0 } == [10, 20, 30])

        #expect(summary.currentHour == 12)
        #expect(summary.hourProfile[12] == 30)
        #expect(summary.hourProfile.compactMap { $0 }.contains(1000) == false)

        #expect(summary.days.map(\.day) == (0..<7).map { LocalDay(year: 2026, month: 10, day: 22 + $0) })
        #expect(summary.days.last?.energy == summary.today)
        #expect(summary.days[5].energy == Energy(wattSeconds: 600, coveredSeconds: 60))
        #expect(summary.days[0].energy == nil)
    }
}
