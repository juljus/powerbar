import Charts
import PowerCore
import SwiftUI

/// Shared look: one accent series, hairline grid, a trailing watt axis with few ticks.
private enum ChartStyle {
    static let line = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
    static let area = LinearGradient(
        colors: [Color.accentColor.opacity(0.28), Color.accentColor.opacity(0.02)],
        startPoint: .top,
        endPoint: .bottom
    )
    /// Recedes behind the one emphasized mark.
    static let muted = Color.gray.opacity(0.5)
    static let height: CGFloat = 64
}

private extension View {
    /// Trailing y axis with up to three hairline gridlines labelled in watts or the given unit.
    func wattAxis(unit: String = "W") -> some View {
        chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.secondary.opacity(0.4))
                AxisValueLabel {
                    if let watts = value.as(Double.self) {
                        Text("\(watts.formatted(.number.precision(.fractionLength(0...1)))) \(unit)").font(.caption2).monospacedDigit()
                    }
                }
            }
        }
    }

    /// Reports the plot-area x value under the pointer, or nil when it leaves.
    func onHoverX<X: Plottable>(_ type: X.Type, _ action: @escaping (X?) -> Void) -> some View {
        chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        guard case .active(let location) = phase, let plot = proxy.plotFrame else {
                            action(nil)
                            return
                        }
                        action(proxy.value(atX: location.x - geometry[plot].origin.x, as: X.self))
                    }
            }
        }
    }
}

/// The hover readout drawn above a rule at the selected x.
private struct Readout: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .monospacedDigit()
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 4))
    }
}

private func readoutRule<X: Plottable>(x: PlottableValue<X>, text: String) -> some ChartContent {
    RuleMark(x: x)
        .foregroundStyle(.secondary.opacity(0.6))
        .lineStyle(StrokeStyle(lineWidth: 1))
        .annotation(position: .top, spacing: 2, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
            Readout(text: text)
        }
}

/// The system draw over the last two minutes, one point per second.
struct LiveChart: View {
    let points: [RecentSeries.Point]
    let window: TimeInterval

    @State private var hovered: Date?

    var body: some View {
        if let last = points.last {
            let start = last.time.addingTimeInterval(-window)
            Chart {
                    ForEach(points, id: \.time) { point in
                        AreaMark(x: .value("Time", point.time), y: .value("Watts", point.watts))
                            .foregroundStyle(ChartStyle.area)
                        LineMark(x: .value("Time", point.time), y: .value("Watts", point.watts))
                            .foregroundStyle(Color.accentColor)
                            .lineStyle(ChartStyle.line)
                    }
                    if let point = nearest(hovered) {
                        readoutRule(x: .value("Time", point.time), text: "\(point.time.formatted(.dateTime.hour().minute().second()))  \(PowerFormat.watts(point.watts))")
                    }
                }
                .chartXScale(domain: start...last.time)
                .chartXAxis {
                    AxisMarks(values: [start, last.time]) { value in
                        AxisValueLabel(anchor: value.index == 0 ? .topLeading : .topTrailing) {
                            Text(value.index == 0 ? "\(Int(window / 60)) min ago" : "now").font(.caption2)
                        }
                    }
                }
                .wattAxis()
                .onHoverX(Date.self) { hovered = $0 }
                .frame(height: ChartStyle.height + 14)
        }
    }

    private func nearest(_ time: Date?) -> RecentSeries.Point? {
        guard let time else { return nil }
        return points.min { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }
    }
}

/// Ten-minute means over the last 24 h; buckets without samples break the line.
struct DayChart: View {
    let summary: HistorySummary

    @State private var hovered: Date?

    private var runs: [[LineRuns.Point]] { LineRuns.split(summary.last24h) }

    var body: some View {
        if summary.last24h.contains(where: { $0 != nil }) {
            VStack(alignment: .leading, spacing: 2) {
                Chart {
                    ForEach(Array(runs.enumerated()), id: \.offset) { run, points in
                        ForEach(points, id: \.index) { point in
                            AreaMark(x: .value("Time", start(point.index)), y: .value("Watts", point.value), series: .value("Run", run))
                                .foregroundStyle(ChartStyle.area)
                            LineMark(x: .value("Time", start(point.index)), y: .value("Watts", point.value), series: .value("Run", run))
                                .foregroundStyle(Color.accentColor)
                                .lineStyle(ChartStyle.line)
                        }
                        if points.count == 1, let point = points.first {
                            PointMark(x: .value("Time", start(point.index)), y: .value("Watts", point.value))
                                .foregroundStyle(Color.accentColor)
                                .symbolSize(16)
                        }
                    }
                    if let (index, watts) = bucket(at: hovered) {
                        let from = start(index)
                        let to = from.addingTimeInterval(TimeInterval(HistorySummary.bucketSeconds))
                        readoutRule(x: .value("Time", from), text: "\(clock(from))\u{2013}\(clock(to))  \(PowerFormat.watts(watts))")
                    }
                }
                .chartXScale(domain: start(0)...start(summary.last24h.count))
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.secondary.opacity(0.25))
                        AxisValueLabel(format: .dateTime.hour(), centered: false).font(.caption2)
                    }
                }
                .wattAxis()
                .onHoverX(Date.self) { hovered = $0 }
                .frame(height: ChartStyle.height + 14)
            }
        } else {
            Text("No samples in the last 24 h").foregroundStyle(.secondary)
        }
    }

    private func start(_ index: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(summary.last24hStart + index * HistorySummary.bucketSeconds))
    }

    private func bucket(at time: Date?) -> (Int, Double)? {
        guard let time else { return nil }
        let index = Int(time.timeIntervalSince1970 - TimeInterval(summary.last24hStart)) / HistorySummary.bucketSeconds
        guard summary.last24h.indices.contains(index), let watts = summary.last24h[index] else { return nil }
        return (index, watts)
    }

    private func clock(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}

/// Mean draw per hour of day over the last 7 days; the current hour stands out.
struct HourProfileChart: View {
    let values: [Double?]
    let currentHour: Int

    @State private var hovered: Int?

    var body: some View {
        Chart {
            ForEach(values.indices, id: \.self) { hour in
                if let watts = values[hour] {
                    bar(hour: hour, watts: watts)
                }
            }
            if let hovered, let watts = values[hovered] {
                readoutRule(x: .value("Hour", hovered), text: String(format: "%02d:00  ", hovered) + PowerFormat.watts(watts))
            }
        }
        .chartXScale(domain: -0.5...23.5)
        .chartXAxis {
            AxisMarks(values: [0, 6, 12, 18]) { value in
                AxisValueLabel {
                    if let hour = value.as(Int.self) { Text(String(format: "%02d", hour)).font(.caption2) }
                }
            }
        }
        .wattAxis()
        .onHoverX(Double.self) { x in
            hovered = x.map { Int($0.rounded()) }.flatMap { values.indices.contains($0) ? $0 : nil }
        }
        .frame(height: ChartStyle.height + 14)
    }

    private func bar(hour: Int, watts: Double) -> some ChartContent {
        let halfWidth: Double = 0.35
        let center = Double(hour)
        let xStart: PlottableValue<Double> = .value("Hour", center - halfWidth)
        let xEnd: PlottableValue<Double> = .value("Hour", center + halfWidth)
        let yStart: PlottableValue<Double> = .value("Watts", 0)
        let yEnd: PlottableValue<Double> = .value("Watts", watts)
        let style: Color = hour == currentHour ? .accentColor : ChartStyle.muted
        return RectangleMark(xStart: xStart, xEnd: xEnd, yStart: yStart, yEnd: yEnd)
        .foregroundStyle(style)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2))
    }
}

/// Energy per local day over the last 7 days; days without samples keep their slot but get no bar.
struct DayEnergyChart: View {
    let days: [DayEnergy]

    @State private var hovered: String?

    private struct Slot: Identifiable {
        let label: String
        let energy: Energy?
        let isToday: Bool
        var id: String { label }
    }

    private var slots: [Slot] {
        days.enumerated().map { index, day in
            let isToday = index == days.count - 1
            return Slot(label: isToday ? "today" : weekday(day.day), energy: day.energy, isToday: isToday)
        }
    }

    var body: some View {
        let slots = slots
        if slots.allSatisfy({ $0.energy == nil }) {
            Text("No samples in the last 7 days").foregroundStyle(.secondary)
        } else {
            Chart {
                ForEach(slots) { slot in
                    if let energy = slot.energy {
                        BarMark(x: .value("Day", slot.label), y: .value("Energy", energy.wattHours), width: .ratio(0.6))
                            .foregroundStyle(Color.accentColor)
                            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
                            .annotation(position: .top, spacing: 2) {
                                Text(PowerFormat.value(energy.wattHours) + (slot.isToday ? " so far" : ""))
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                            }
                    }
                }
                if let slot = slots.first(where: { $0.label == hovered }), let energy = slot.energy {
                    readoutRule(
                        x: .value("Day", slot.label),
                        text: String(format: "%@ avg over %.1f h logged", PowerFormat.watts(energy.averageWatts), Double(energy.coveredSeconds) / 3600)
                    )
                }
            }
            .chartXScale(domain: slots.map(\.label))
            .chartXAxis {
                AxisMarks { _ in AxisValueLabel().font(.caption2) }
            }
            .chartYAxis(.hidden)
            .onHoverX(String.self) { hovered = $0 }
            .frame(height: ChartStyle.height + 20)
        }
    }

    private func weekday(_ day: LocalDay) -> String {
        let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day))!
        return date.formatted(.dateTime.weekday(.abbreviated))
    }
}
