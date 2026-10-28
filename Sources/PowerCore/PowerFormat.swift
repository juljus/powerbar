import Foundation

public enum PowerFormat {
    public static func watts(_ watts: Double) -> String {
        "\(value(watts)) W"
    }

    /// Signed battery flow with its direction, e.g. "+3.2 W charging".
    public static func flow(_ watts: Double) -> String {
        let text = String(format: "%.1f", abs(watts))
        guard text != "0.0" else { return "0.0 W idle" }
        return watts > 0 ? "+\(text) W charging" : "\u{2212}\(text) W draining"
    }

    public static func wattHours(_ wattHours: Double) -> String {
        "\(value(wattHours)) Wh"
    }

    public static func charger(_ charger: Charger?) -> String {
        guard let charger else { return "not connected" }
        let name = charger.name.map { " \($0)" } ?? ""
        return "\(charger.ratedWatts) W\(name), delivering \(watts(charger.inputWatts))"
    }

    /// Why the battery drains although the charger is connected; nil when it does not.
    public static func drainExplanation(_ reading: LiveReading) -> String? {
        guard reading.isDrainingOnCharger, let charger = reading.charger else { return nil }
        return "On the charger, but it delivers \(watts(charger.inputWatts)) of the \(watts(reading.systemLoadWatts)) draw, so the battery covers the rest."
    }

    /// One decimal below 10, whole numbers above.
    public static func value(_ value: Double) -> String {
        let oneDecimal = (value * 10).rounded() / 10
        return oneDecimal < 10 ? String(format: "%.1f", oneDecimal) : String(format: "%.0f", value)
    }
}
