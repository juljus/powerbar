import Testing
@testable import PowerCore

private func row(_ t: Int, adapter: Double = 0, volts: Double = 12000, amps: Double = -1000) -> BatteryRow {
    BatteryRow(timestamp: t, voltageMillivolts: volts, amperageMilliamps: amps, adapterPowerMilliwatts: adapter)
}

@Suite struct BatteryRowTests {
    @Test func loadOnBatteryIsDischargePower() {
        let r = row(0, adapter: 0, volts: 12000, amps: -1500)
        #expect(r.batteryFlowWatts == -18)
        #expect(r.systemLoadWatts == 18)
    }

    @Test func loadOnChargerSubtractsChargingFlow() {
        let r = row(0, adapter: 30000, volts: 12000, amps: 1000)
        #expect(r.batteryFlowWatts == 12)
        #expect(r.systemLoadWatts == 18)
    }

    @Test func loadOnChargerAddsDrainingFlow() {
        let r = row(0, adapter: 8000, volts: 11635, amps: -1072)
        #expect(abs(r.systemLoadWatts - (8 + 11635.0 * 1072 / 1e6)) < 1e-9)
    }
}

@Suite struct LoadSeriesTests {
    @Test func mergeSortsAndLaterSourceWinsOnDuplicateTimestamp() {
        let archive = [row(120, amps: -1000), row(60, amps: -1000)]
        let current = [row(120, amps: -2000), row(180)]
        let merged = LoadSeries.merge([archive, current])
        #expect(merged.map(\.timestamp) == [60, 120, 180])
        #expect(merged[1].amperageMilliamps == -2000)
    }

    @Test func sampleDurationIsGapToNextRowAndLastRowGetsSixtySeconds() {
        let samples = LoadSeries.samples([row(0), row(50), row(110)])
        #expect(samples.map(\.durationSeconds) == [50, 60, 60])
    }

    @Test func sampleDurationIsCappedAtTwoMinutes() {
        let samples = LoadSeries.samples([row(0), row(3600)])
        #expect(samples.map(\.durationSeconds) == [120, 60])
    }

    @Test func negativeLoadRowsAreSkippedButStillEndThePreviousSample() {
        let transient = row(60, adapter: 30000, volts: 12000, amps: 3000)
        #expect(transient.systemLoadWatts < 0)
        let samples = LoadSeries.samples([row(0), transient, row(100)])
        #expect(samples.map(\.timestamp) == [0, 100])
        #expect(samples.map(\.durationSeconds) == [60, 60])
    }

    @Test func sampleCarriesLoadWatts() {
        let samples = LoadSeries.samples([row(0, volts: 10000, amps: -1500)])
        #expect(samples == [LoadSample(timestamp: 0, durationSeconds: 60, watts: 15)])
        #expect(samples[0].energyWattSeconds == 900)
    }
}
