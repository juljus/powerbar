import Foundation
import Observation
import PowerCore

@MainActor @Observable
final class PowerModel {
    private(set) var live: Result<LiveReading, LiveReadingError>
    /// Nil until the first history load finishes.
    private(set) var history: Result<HistorySummary, any Error>?

    @ObservationIgnored private let battery: Result<BatteryService, LiveReadingError>
    @ObservationIgnored private let store: PowerlogStore
    @ObservationIgnored private var historyLoad: Task<Void, Never>?

    init() {
        battery = Result { () throws(LiveReadingError) in try BatteryService() }
        live = battery.flatMap { service in Result { () throws(LiveReadingError) in try service.read() } }
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        store = PowerlogStore(
            batteryLifeDirectory: PowerlogStore.systemBatteryLifeDirectory,
            cacheDirectory: caches.appendingPathComponent("PowerBar")
        )
    }

    func pollLive() {
        guard case .success(let service) = battery else { return }
        live = Result { () throws(LiveReadingError) in try service.read() }
    }

    /// Starts a history load unless one is running; `completion` runs after the model updates.
    func reloadHistory(completion: @escaping @MainActor () -> Void) {
        guard historyLoad == nil else { return }
        historyLoad = Task {
            let result = await Self.summarize(store)
            history = result
            historyLoad = nil
            completion()
        }
    }

    @concurrent
    private static func summarize(_ store: PowerlogStore) async -> Result<HistorySummary, any Error> {
        do {
            let rows = try await store.loadRows()
            let now = Int(Date().timeIntervalSince1970)
            return .success(HistorySummary(samples: LoadSeries.samples(rows), now: now, calendar: .current))
        } catch {
            return .failure(error)
        }
    }
}
