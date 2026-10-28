import PowerCore
import SwiftUI

struct DropdownView: View {
    static let width: CGFloat = 300

    let model: PowerModel
    /// Reports the content's size whenever it changes, such as when the history arrives.
    let onSize: @MainActor (CGSize) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NowSection(systemPower: model.systemPower, battery: model.live)
            Divider()
            switch model.history {
            case nil:
                Text("Loading history\u{2026}").foregroundStyle(.secondary)
            case .failure(let error):
                ErrorText(title: "Cannot read the power history", message: error.description)
            case .success(let summary):
                HistorySections(summary: summary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: Self.width, alignment: .leading)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onSize($0) }
    }
}

private struct NowSection: View {
    let systemPower: Result<Double, SMCError>
    let battery: Result<LiveReading, LiveReadingError>

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch systemPower {
            case .failure(let error):
                ErrorText(title: "Cannot read the system power", message: error.description)
            case .success(let watts):
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(PowerFormat.watts(watts))
                        .font(.system(size: 26, weight: .semibold))
                        .monospacedDigit()
                    Text("system draw").foregroundStyle(.secondary)
                }
            }
            switch battery {
            case .failure(let error):
                ErrorText(title: "Cannot read the battery", message: error.description)
            case .success(let reading):
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
                    GridRow {
                        Text("Charger").foregroundStyle(.secondary)
                        Text(PowerFormat.charger(reading.charger))
                    }
                    GridRow {
                        Text("Battery").foregroundStyle(.secondary)
                        Text("\(reading.batteryPercent) %, \(PowerFormat.flow(reading.batteryFlowWatts))")
                    }
                }
                .monospacedDigit()
                if let explanation = PowerFormat.drainExplanation(reading) {
                    Label(explanation, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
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
                HourProfile(values: summary.hourProfile, currentHour: summary.currentHour)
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
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
