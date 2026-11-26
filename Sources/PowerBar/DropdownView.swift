import PowerCore
import SwiftUI

struct DropdownView: View {
    static let width: CGFloat = 300

    let model: PowerModel
    /// Reports the content's size whenever it changes, such as when the history arrives.
    let onSize: @MainActor (CGSize) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NowSection(live: model.live)
            LiveChart(points: model.recent.points, window: PowerModel.recentWindow)
            Divider()
            switch model.history {
            case nil:
                PendingLabel("Loading history")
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
    let live: Result<LiveReading, SMCError>

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch live {
            case .failure(let error):
                ErrorText(title: "Cannot read the SMC power sensors", message: error.description)
            case .success(let reading):
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(PowerFormat.watts(reading.systemWatts))
                        .font(.system(size: 26, weight: .semibold))
                        .monospacedDigit()
                    Text("system draw").foregroundStyle(.secondary)
                }
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
                    GridRow {
                        Text("Charger").foregroundStyle(.secondary)
                        ChargerText(charger: reading.charger)
                    }
                    GridRow {
                        Text("Battery").foregroundStyle(.secondary)
                        switch reading.batteryPercent {
                        case .success(let percent): Text("\(percent) %, \(PowerFormat.flow(reading.batteryFlowWatts))")
                        case .failure: Text(PowerFormat.flow(reading.batteryFlowWatts))
                        }
                    }
                }
                .monospacedDigit()
                if case .failure(let error) = reading.batteryPercent {
                    ErrorText(title: "Cannot read the battery gauge", message: error.description)
                }
                if let explanation = PowerFormat.drainExplanation(reading) {
                    Label(explanation, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct ChargerText: View {
    let charger: Charger?

    var body: some View {
        if let charger {
            HStack(spacing: 4) {
                switch charger.adapter {
                case .known(let adapter): Text("\(PowerFormat.adapter(adapter)),")
                case .pending: PendingLabel("identifying,")
                case .unavailable: EmptyView()
                }
                Text(PowerFormat.delivering(charger.inputWatts))
            }
        } else {
            Text("not connected")
        }
    }
}

/// Marks a value the app is still waiting for.
struct PendingLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        HStack(spacing: 5) {
            ProgressView().controlSize(.mini)
            Text(text).foregroundStyle(.secondary)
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
                DayChart(summary: summary)
            }
            Section("Hour of day, 7-day average") {
                HourProfileChart(values: summary.hourProfile, currentHour: summary.currentHour)
            }
            Section("Energy per day, Wh") {
                DayEnergyChart(days: summary.days)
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
