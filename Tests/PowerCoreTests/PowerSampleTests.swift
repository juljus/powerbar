import Testing
@testable import PowerCore

private func raw(system: Double = 6, charger: Double = 0, milliamps: Double = -500, millivolts: Double = 11_400) -> SMCPowerReading {
    SMCPowerReading(systemWatts: system, chargerInputWatts: charger, batteryMilliamps: milliamps, batteryMillivolts: millivolts)
}

@Suite struct SMCPowerReadingTests {
    @Test func batteryFlowIsSignedCurrentTimesVoltage() {
        #expect(raw(milliamps: -811, millivolts: 11_428).batteryFlowWatts == -811 * 11_428 / 1e6)
        #expect(raw(milliamps: 1_000, millivolts: 12_000).batteryFlowWatts == 12)
    }

    @Test func chargerCountsAsConnectedAboveHalfAWatt() {
        #expect(!raw(charger: 0).chargerConnected)
        #expect(!raw(charger: 0.5).chargerConnected)
        #expect(raw(charger: 0.6).chargerConnected)
    }
}

@Suite struct PowerSmootherTests {
    private let start = ContinuousClock.now

    private func at(_ seconds: Double) -> ContinuousClock.Instant {
        start.advanced(by: .seconds(seconds))
    }

    @Test func everyWattFigureIsAThreeSecondMean() {
        var smoother = PowerSmoother()
        _ = smoother.add(raw(system: 6, charger: 20, milliamps: 1_000, millivolts: 12_000), at: at(0))
        _ = smoother.add(raw(system: 9, charger: 30, milliamps: 2_000, millivolts: 12_000), at: at(1))
        let sample = smoother.add(raw(system: 12, charger: 40, milliamps: 3_000, millivolts: 12_000), at: at(2))
        #expect(sample == PowerSample(systemWatts: 9, batteryFlowWatts: 24, chargerInputWatts: 30, chargerConnected: true))
    }

    /// Plugging in or out shows on the next tick, while the watt figures settle over the window.
    @Test func connectionFollowsTheNewestReadingNotTheMean() {
        var smoother = PowerSmoother()
        _ = smoother.add(raw(charger: 30), at: at(0))
        _ = smoother.add(raw(charger: 30), at: at(1))
        let unplugged = smoother.add(raw(charger: 0), at: at(2))
        #expect(!unplugged.chargerConnected)
        #expect(unplugged.chargerInputWatts == 20)
    }
}
