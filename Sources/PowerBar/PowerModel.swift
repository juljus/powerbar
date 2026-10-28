import Foundation
import Observation
import PowerCore

@MainActor @Observable
final class PowerModel {
    /// SMC total system power, 3 s mean.
    private(set) var systemPower: Result<Double, SMCError>
    private(set) var live: Result<LiveReading, LiveReadingError>
    /// Nil until the first history load finishes.
    private(set) var history: Result<HistorySummary, PowerlogError>?

    @ObservationIgnored private let meter = SystemPowerMeter()
    @ObservationIgnored private let battery: Result<BatteryService, LiveReadingError>
    @ObservationIgnored private let store: PowerlogStore
    @ObservationIgnored private var historyLoad: Task<Void, Never>?

    init() {
        systemPower = meter.sample()
        battery = Result { () throws(LiveReadingError) in try BatteryService() }
        live = battery.flatMap { service in Result { () throws(LiveReadingError) in try service.read() } }
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        store = PowerlogStore(
            batteryLifeDirectory: PowerlogStore.systemBatteryLifeDirectory,
            cacheDirectory: caches.appendingPathComponent("PowerBar")
        )
    }

    func sampleSystemPower() {
        systemPower = meter.sample()
    }

    /// Closes the SMC connection.
    func close() {
        meter.close()
    }

    func pollLive() {
        guard case .success(let service) = battery else { return }
        live = Result { () throws(LiveReadingError) in try service.read() }
    }

    /// Starts a history load unless one is already running.
    func reloadHistory() {
        guard historyLoad == nil else { return }
        historyLoad = Task {
            history = await Self.summarize(store)
            historyLoad = nil
        }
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
