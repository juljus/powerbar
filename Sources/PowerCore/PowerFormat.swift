import Foundation

public enum PowerFormat {
    public static func watts(_ watts: Double) -> String {
        "\(magnitude(watts)) W"
    }

    /// Signed battery flow: "+" charging, minus sign draining.
    public static func flow(_ watts: Double) -> String {
        let text = String(format: "%.1f", abs(watts))
        guard text != "0.0" else { return "0.0 W" }
        return "\(watts > 0 ? "+" : "\u{2212}")\(text) W"
    }

    public static func wattHours(_ wattHours: Double) -> String {
        "\(magnitude(wattHours)) Wh"
    }

    private static func magnitude(_ value: Double) -> String {
        let oneDecimal = (value * 10).rounded() / 10
        return oneDecimal < 10 ? String(format: "%.1f", oneDecimal) : String(format: "%.0f", value)
    }
}
