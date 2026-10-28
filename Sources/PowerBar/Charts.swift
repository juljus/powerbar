import PowerCore
import SwiftUI

/// Line through consecutive buckets; buckets without samples break the line.
struct Sparkline: View {
    let values: [Double?]

    var body: some View {
        if let peak = values.compactMap({ $0 }).max() {
            VStack(alignment: .leading, spacing: 2) {
                Canvas { context, size in
                    draw(in: &context, size: size, top: max(peak, 1))
                }
                .frame(height: 48)
                .overlay(alignment: .topLeading) {
                    Text("peak \(PowerFormat.watts(peak))").font(.caption2).foregroundStyle(.secondary)
                }
                HStack {
                    Text("24 h ago")
                    Spacer()
                    Text("now")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        } else {
            Text("No samples in the last 24 h").foregroundStyle(.secondary)
        }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, top: Double) {
        let step = size.width / CGFloat(values.count - 1)
        func point(_ index: Int, _ value: Double) -> CGPoint {
            CGPoint(x: CGFloat(index) * step, y: size.height * (1 - CGFloat(value / top)))
        }
        for run in runs() {
            if run.count == 1, let (index, value) = run.first {
                let center = point(index, value)
                context.fill(Path(ellipseIn: CGRect(x: center.x - 1.5, y: center.y - 1.5, width: 3, height: 3)), with: .color(.accentColor))
                continue
            }
            var line = Path()
            line.addLines(run.map { point($0.index, $0.value) })
            var area = line
            area.addLine(to: CGPoint(x: point(run.last!.index, 0).x, y: size.height))
            area.addLine(to: CGPoint(x: point(run.first!.index, 0).x, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .color(.accentColor.opacity(0.18)))
            context.stroke(line, with: .color(.accentColor), lineWidth: 1.5)
        }
    }

    private func runs() -> [[(index: Int, value: Double)]] {
        var runs: [[(index: Int, value: Double)]] = [[]]
        for (index, value) in values.enumerated() {
            if let value {
                runs[runs.count - 1].append((index, value))
            } else if !runs[runs.count - 1].isEmpty {
                runs.append([])
            }
        }
        return runs.filter { !$0.isEmpty }
    }
}

/// 24 bars, one per local hour; the current hour is emphasized.
struct HourProfile: View {
    let values: [Double?]
    let currentHour: Int

    var body: some View {
        let top = max(values.compactMap { $0 }.max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(values.indices, id: \.self) { hour in
                    Bar(fraction: values[hour].map { $0 / top }, height: 40)
                        .opacity(hour == currentHour ? 1 : 0.55)
                        .help(values[hour].map { String(format: "%02d:00 %@", hour, PowerFormat.watts($0)) } ?? "no samples")
                }
            }
            HStack(spacing: 0) {
                ForEach([0, 6, 12, 18], id: \.self) { hour in
                    Text("\(hour)").frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

/// One bar per local day; today is partial and muted.
struct DayBars: View {
    let days: [DayEnergy]

    var body: some View {
        let top = max(days.compactMap { $0.energy?.wattHours }.max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                let isToday = index == days.count - 1
                VStack(spacing: 2) {
                    Text(day.energy.map { PowerFormat.value($0.wattHours) } ?? "\u{2013}")
                        .font(.caption2)
                        .monospacedDigit()
                    Bar(fraction: day.energy.map { $0.wattHours / top }, height: 44)
                        .opacity(isToday ? 0.35 : 0.8)
                    Text(isToday ? "today" : weekday(day.day))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .help(day.energy.map { String(format: "%.1f h logged", Double($0.coveredSeconds) / 3600) } ?? "no samples")
            }
        }
    }

    private func weekday(_ day: LocalDay) -> String {
        let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day))!
        return date.formatted(.dateTime.weekday(.abbreviated))
    }
}

/// A bottom-aligned bar filling `fraction` of `height`; nil leaves the slot empty.
private struct Bar: View {
    let fraction: Double?
    let height: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if let fraction {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.accentColor)
                    .frame(height: max(1, height * CGFloat(fraction)))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }
}
