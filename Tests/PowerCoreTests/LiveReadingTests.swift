import Foundation
import Testing
@testable import PowerCore

/// Shaped like `IORegistryEntryCreateCFProperties` output for `AppleSmartBattery`.
private func properties(
    external: Bool = true,
    amperage: NSNumber = NSNumber(value: UInt64(18_446_744_073_709_550_544)),
    adapter: [String: Any] = ["Watts": 8, "Description": "usb brick"]
) -> [String: Any] {
    [
        "PowerTelemetryData": ["SystemLoad": 16425, "SystemPowerIn": 6100],
        "AdapterDetails": adapter,
        "ExternalConnected": external,
        "CurrentCapacity": 60,
        "Voltage": 11635,
        "InstantAmperage": amperage,
    ]
}

@Suite struct LiveReadingTests {
    @Test func parsesTelemetryAndWrappedNegativeAmperage() throws {
        let reading = try LiveReading(properties: properties())
        #expect(reading.systemLoadWatts == 16.425)
        #expect(reading.batteryPercent == 60)
        #expect(abs(reading.batteryFlowWatts - 11635.0 * -1072 / 1e6) < 1e-9)
        #expect(reading.charger == Charger(ratedWatts: 8, name: "usb brick", inputWatts: 6.1))
    }

    @Test func drainingOnChargerWhenBatteryGivesUpMoreThanOneWatt() throws {
        #expect(try LiveReading(properties: properties()).isDrainingOnCharger)
        #expect(try !LiveReading(properties: properties(amperage: -50)).isDrainingOnCharger)
        #expect(try !LiveReading(properties: properties(amperage: 500)).isDrainingOnCharger)
        #expect(try !LiveReading(properties: properties(external: false)).isDrainingOnCharger)
    }

    @Test func noChargerWhenUnplugged() throws {
        let reading = try LiveReading(properties: properties(external: false, adapter: ["FamilyCode": 0]))
        #expect(reading.charger == nil)
    }

    @Test func chargerWithoutDescriptionHasNoName() throws {
        let reading = try LiveReading(properties: properties(adapter: ["Watts": 96]))
        #expect(reading.charger == Charger(ratedWatts: 96, name: nil, inputWatts: 6.1))
    }

    @Test func missingKeyIsAnError() {
        var props = properties()
        props["PowerTelemetryData"] = ["SystemPowerIn": 6100]
        #expect(throws: LiveReadingError.missing("PowerTelemetryData.SystemLoad")) {
            try LiveReading(properties: props)
        }
    }

    @Test func wrongTypeIsAnError() {
        var props = properties()
        props["ExternalConnected"] = "Yes"
        #expect(throws: LiveReadingError.wrongType("ExternalConnected")) {
            try LiveReading(properties: props)
        }
    }

    @Test func pluggedInWithoutAdapterWattsIsAnError() {
        #expect(throws: LiveReadingError.missing("AdapterDetails.Watts")) {
            try LiveReading(properties: properties(adapter: ["Description": "usb brick"]))
        }
    }
}

@Suite struct MenuBarStatusTests {
    @Test func showsDrawAndFlagsDrainingOnCharger() throws {
        let draining = try LiveReading(properties: properties())
        #expect(MenuBarStatus(live: .success(draining)) == MenuBarStatus(title: "16", kind: .drainingOnCharger))
        let charging = try LiveReading(properties: properties(amperage: 500))
        #expect(MenuBarStatus(live: .success(charging)) == MenuBarStatus(title: "16", kind: .normal))
    }

    @Test func titleIsTheDrawRoundedBeforeChoosingDecimals() {
        let cases: [(Double, String)] = [(0.04, "0.0"), (4.24, "4.2"), (9.94, "9.9"), (9.96, "10"), (17.4, "17"), (99.6, "100")]
        for (watts, title) in cases {
            #expect(MenuBarStatus.title(watts: watts) == title)
        }
    }

    @Test func readErrorShowsNoNumber() {
        #expect(MenuBarStatus(live: .failure(.serviceNotFound)) == MenuBarStatus(title: "--", kind: .error))
    }
}

@Suite struct PowerFormatTests {
    @Test func chargerNamesRatingSourceAndDelivery() {
        #expect(PowerFormat.charger(Charger(ratedWatts: 8, name: "usb brick", inputWatts: 3.96)) == "8 W usb brick, delivering 4.0 W")
        #expect(PowerFormat.charger(Charger(ratedWatts: 96, name: nil, inputWatts: 40.2)) == "96 W, delivering 40 W")
        #expect(PowerFormat.charger(nil) == "not connected")
    }

    @Test func drainExplanationOnlyWhenDrainingOnCharger() throws {
        let draining = try LiveReading(properties: properties())
        #expect(PowerFormat.drainExplanation(draining) == "On the charger, but it delivers 6.1 W of the 16 W draw, so the battery covers the rest.")
        #expect(PowerFormat.drainExplanation(try LiveReading(properties: properties(amperage: 500))) == nil)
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
