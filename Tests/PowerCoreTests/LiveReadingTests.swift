import Foundation
import Testing
@testable import PowerCore

/// Shaped like `IORegistryEntryCreateCFProperty` output for `AppleSmartBattery`.
private func properties(
    external: Bool = true,
    adapter: [String: Any] = ["Watts": 8, "Description": "usb brick"]
) -> [String: Any] {
    ["AdapterDetails": adapter, "ExternalConnected": external, "CurrentCapacity": 60]
}

private let brick = Adapter(ratedWatts: 8, name: "usb brick")

private func power(flow: Double = -12, charger: Double = 6.1, connected: Bool = true) -> PowerSample {
    PowerSample(systemWatts: 17.4, batteryFlowWatts: flow, chargerInputWatts: charger, chargerConnected: connected)
}

private func live(_ power: PowerSample, gauge: Result<GaugeReading, GaugeError> = .success(GaugeReading(batteryPercent: 60, adapter: brick))) -> LiveReading {
    LiveReading(power: power, gauge: gauge)
}

@Suite struct GaugeReadingTests {
    @Test func parsesPercentAndAdapter() throws {
        #expect(try GaugeReading(properties: properties()) == GaugeReading(batteryPercent: 60, adapter: brick))
    }

    @Test func noAdapterWhenUnplugged() throws {
        #expect(try GaugeReading(properties: properties(external: false, adapter: ["FamilyCode": 0])).adapter == nil)
    }

    @Test func adapterWithoutDescriptionHasNoName() throws {
        #expect(try GaugeReading(properties: properties(adapter: ["Watts": 96])).adapter == Adapter(ratedWatts: 96, name: nil))
    }

    @Test func missingKeyIsAnError() {
        var props = properties()
        props["CurrentCapacity"] = nil
        #expect(throws: GaugeError.missing("CurrentCapacity")) {
            try GaugeReading(properties: props)
        }
    }

    @Test func wrongTypeIsAnError() {
        var props = properties()
        props["ExternalConnected"] = "Yes"
        #expect(throws: GaugeError.wrongType("ExternalConnected")) {
            try GaugeReading(properties: props)
        }
    }

    @Test func pluggedInWithoutAdapterWattsIsAnError() {
        #expect(throws: GaugeError.missing("AdapterDetails.Watts")) {
            try GaugeReading(properties: properties(adapter: ["Description": "usb brick"]))
        }
    }
}

@Suite struct LiveReadingTests {
    @Test func takesWattsFromTheSMCAndTheAdapterFromTheGauge() {
        let reading = live(power())
        #expect(reading.systemWatts == 17.4)
        #expect(reading.batteryFlowWatts == -12)
        #expect(reading.batteryPercent == .success(60))
        #expect(reading.charger == Charger(inputWatts: 6.1, adapter: .known(brick)))
    }

    @Test func noChargerWhenTheSMCSeesNoneEvenIfTheGaugeStillDoes() {
        #expect(live(power(connected: false)).charger == nil)
    }

    @Test func adapterIsPendingUntilTheGaugeCatchesUpWithAPlugIn() {
        let reading = live(power(), gauge: .success(GaugeReading(batteryPercent: 60, adapter: nil)))
        #expect(reading.charger == Charger(inputWatts: 6.1, adapter: .pending))
    }

    @Test func adapterIsUnavailableWhenTheGaugeFails() {
        let reading = live(power(), gauge: .failure(.serviceNotFound))
        #expect(reading.charger == Charger(inputWatts: 6.1, adapter: .unavailable))
        #expect(reading.batteryPercent == .failure(.serviceNotFound))
    }

    @Test func drainingOnChargerWhenBatteryGivesUpMoreThanOneWatt() {
        #expect(live(power(flow: -12)).isDrainingOnCharger)
        #expect(!live(power(flow: -0.5)).isDrainingOnCharger)
        #expect(!live(power(flow: 5)).isDrainingOnCharger)
        #expect(!live(power(flow: -12, connected: false)).isDrainingOnCharger)
    }
}

@Suite struct MenuBarStatusTests {
    @Test func showsTheSystemPowerAndFlagsDrainingOnCharger() {
        #expect(MenuBarStatus(.success(live(power(flow: -12)))) == MenuBarStatus(title: "17", kind: .drainingOnCharger))
        #expect(MenuBarStatus(.success(live(power(flow: 5)))) == MenuBarStatus(title: "17", kind: .normal))
    }

    @Test func titlesUpTo999WattsFitTheFixedWidth() {
        for tenths in 0...9_994 {
            #expect(PowerFormat.value(Double(tenths) / 10).count <= MenuBarStatus.maxTitleLength)
        }
        #expect(MenuBarStatus(.failure(.serviceNotFound)).title.count <= MenuBarStatus.maxTitleLength)
    }

    @Test func titleIsTheDrawRoundedBeforeChoosingDecimals() {
        let cases: [(Double, String)] = [(0.04, "0.0"), (4.24, "4.2"), (9.94, "9.9"), (9.96, "10"), (17.4, "17"), (99.6, "100")]
        for (watts, title) in cases {
            #expect(PowerFormat.value(watts) == title)
        }
    }

    @Test func smcErrorShowsNoNumber() {
        #expect(MenuBarStatus(.failure(.serviceNotFound)) == MenuBarStatus(title: "--", kind: .systemPowerError))
    }

    @Test func gaugeErrorKeepsTheNumberButMarksTheError() {
        let reading = live(power(flow: 5), gauge: .failure(.serviceNotFound))
        #expect(MenuBarStatus(.success(reading)) == MenuBarStatus(title: "17", kind: .batteryError))
    }
}

@Suite struct PowerFormatTests {
    @Test func adapterNamesRatingAndSource() {
        #expect(PowerFormat.adapter(brick) == "8 W usb brick")
        #expect(PowerFormat.adapter(Adapter(ratedWatts: 96, name: nil)) == "96 W")
    }

    @Test func deliveringNamesTheInputPower() {
        #expect(PowerFormat.delivering(3.96) == "delivering 4.0 W")
        #expect(PowerFormat.delivering(40.2) == "delivering 40 W")
    }

    @Test func drainExplanationOnlyWhenDrainingOnCharger() {
        #expect(PowerFormat.drainExplanation(live(power(flow: -12))) == "On the charger, but it delivers only 6.1 W, so the battery still drains 12 W.")
        #expect(PowerFormat.drainExplanation(live(power(flow: 5))) == nil)
    }

    @Test func valueUsesOneDecimalBelowTen() {
        #expect(PowerFormat.value(38.7) == "39")
        #expect(PowerFormat.value(4.26) == "4.3")
    }

    @Test func wattsUseOneDecimalBelowTen() {
        #expect(PowerFormat.watts(17.09) == "17 W")
        #expect(PowerFormat.watts(8.44) == "8.4 W")
        #expect(PowerFormat.watts(9.96) == "10 W")
        #expect(PowerFormat.watts(0) == "0.0 W")
    }

    @Test func flowIsSignedWithOneDecimalAndNamesTheDirection() {
        #expect(PowerFormat.flow(3.24) == "+3.2 W charging")
        #expect(PowerFormat.flow(-12.47) == "\u{2212}12.5 W draining")
        #expect(PowerFormat.flow(-0.04) == "0.0 W idle")
    }

    @Test func wattHoursUseOneDecimalBelowTen() {
        #expect(PowerFormat.wattHours(123.4) == "123 Wh")
        #expect(PowerFormat.wattHours(4.26) == "4.3 Wh")
    }
}
