import PowerCore
import SwiftUI

struct DropdownView: View {
    static let width: CGFloat = 300

    let model: PowerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NowSection(live: model.live)
            Divider()
            switch model.history {
            case nil:
                Text("Loading history\u{2026}").foregroundStyle(.secondary)
            case .failure(let error):
                ErrorText(title: "Cannot read the power history", error: error)
            case .success(let summary):
                HistorySections(summary: summary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: Self.width, alignment: .leading)
    }
}

private struct NowSection: View {
    let live: Result<LiveReading, LiveReadingError>

    var body: some View {
        switch live {
        case .failure(let error):
            ErrorText(title: "Cannot read the battery", error: error)
        case .success(let reading):
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(PowerFormat.watts(reading.systemLoadWatts))
                        .font(.system(size: 26, weight: .semibold))
                        .monospacedDigit()
                    Text("system draw").foregroundStyle(.secondary)
                }
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
                    GridRow {
                        Text("Charger").foregroundStyle(.secondary)
                        Text(chargerText(reading.charger))
                    }
                    GridRow {
                        Text("Battery").foregroundStyle(.secondary)
                        Text("\(reading.batteryPercent) %, \(PowerFormat.flow(reading.batteryFlowWatts))")
                    }
                }
                .monospacedDigit()
                if reading.isDrainingOnCharger, let charger = reading.charger {
                    Label(
                        "On the charger, but it delivers \(PowerFormat.watts(charger.inputWatts)) of the \(PowerFormat.watts(reading.systemLoadWatts)) draw, so the battery covers the rest.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func chargerText(_ charger: Charger?) -> String {
        guard let charger else { return "not connected" }
        let name = charger.name.map { " \($0)" } ?? ""
        return "\(charger.ratedWatts) W\(name), delivering \(PowerFormat.watts(charger.inputWatts))"
    }
}

private struct HistorySections: View {
    let summary: HistorySummary

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Section("Today so far") {
                if let today = summary.today {
                    Text("\(PowerFormat.wattHours(today.wattHours)), \(PowerFormat.watts(today.averageWatts)) average")
                        .monospacedDigit()
                    Text(String(format: "over %.1f h the log covers", Double(today.coveredSeconds) / 3600))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("No samples logged today").foregroundStyle(.secondary)
                }
            }
            Section("Last 24 h, 10-minute means") {
                Sparkline(values: summary.last24h)
            }
            Section("Hour of day, 7-day average") {
                HourProfile(values: summary.hourProfile)
            }
            Section("Energy per day, Wh") {
                DayBars(days: summary.days)
            }
        }
    }
}

private struct Section<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            content
        }
    }
}

private struct ErrorText: View {
    let title: String
    let error: any Error

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(String(describing: error))
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
