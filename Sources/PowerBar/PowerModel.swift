import Foundation
import Observation
import PowerCore

@MainActor @Observable
final class PowerModel {
    static let recentWindow: TimeInterval = 120

    /// Refreshed once per second, the SMC's own refresh rate.
    private(set) var live: Result<LiveReading, SMCError>
    /// System draw over the last `recentWindow`, for the live chart.
    private(set) var recent = RecentSeries(window: PowerModel.recentWindow)
    /// Nil until the first history load finishes.
    private(set) var history: Result<HistorySummary, PowerlogError>?

    @ObservationIgnored private let meter = PowerMeter()
    @ObservationIgnored private let gauge: Result<BatteryGauge, GaugeError>
    @ObservationIgnored private let store: PowerlogStore
    @ObservationIgnored private var historyLoad: Task<Void, Never>?

    init() {
        let gauge = Result { () throws(GaugeError) in try BatteryGauge() }
        self.gauge = gauge
        live = Self.read(meter: meter, gauge: gauge)
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        store = PowerlogStore(
            batteryLifeDirectory: PowerlogStore.systemBatteryLifeDirectory,
            cacheDirectory: caches.appendingPathComponent("PowerBar")
        )
    }

    func tick() {
        live = Self.read(meter: meter, gauge: gauge)
        if case .success(let reading) = live {
            recent.append(reading.systemWatts, at: Date())
        }
    }

    /// Closes the SMC connection.
    func close() {
        meter.close()
    }

    /// The gauge registry read is cheap, so it runs every tick and its values show within a second of being published.
    private static func read(meter: PowerMeter, gauge: Result<BatteryGauge, GaugeError>) -> Result<LiveReading, SMCError> {
        let reading = gauge.flatMap { gauge in Result { () throws(GaugeError) in try gauge.read() } }
        return meter.sample().map { LiveReading(power: $0, gauge: reading) }
    }

    /// Starts a history load unless one is already running.
    func reloadHistory() {
        guard historyLoad == nil else { return }
        historyLoad = Task {
            history = await Self.summarize(store)
            historyLoad = nil
        }
    }

    /// Waits for a running history load, if any.
    func historyLoaded() async {
        await historyLoad?.value
    }

    @concurrent
    private static func summarize(_ store: PowerlogStore) async -> Result<HistorySummary, PowerlogError> {
        let rows: [BatteryRow]
        do {
            rows = try await store.loadRows()
        } catch {
            return .failure(error)
        }
        let now = Int(Date().timeIntervalSince1970)
        return .success(HistorySummary(samples: LoadSeries.samples(rows), now: now, calendar: .current))
    }
}
