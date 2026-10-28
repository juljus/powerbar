import Foundation
import Testing
@testable import PowerCore

private func run(_ tool: String, _ arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = arguments
    try process.run()
    process.waitUntilExit()
    #expect(process.terminationStatus == 0)
}

/// A powerlog-shaped database with one battery row per timestamp, all drawing `amperage` at 10 V on battery.
private func makeDatabase(at url: URL, timestamps: [Double], amperage: Int) throws {
    let values = timestamps.map { "(\($0), 50, 10000, \(amperage), 0, 0)" }.joined(separator: ",")
    try run("/usr/bin/sqlite3", [url.path, """
        create table PLBatteryAgent_EventBackward_Battery(timestamp real, Level integer, Voltage real, InstantAmperage integer, AdapterPower real, ExternalConnected integer);
        insert into PLBatteryAgent_EventBackward_Battery values \(values);
        insert into PLBatteryAgent_EventBackward_Battery values (99999, 50, null, -1000, 0, 0);
        """])
}

private func makeArchive(in dir: URL, name: String, timestamps: [Double], amperage: Int, modified: Date) throws {
    let db = dir.appendingPathComponent(name)
    try makeDatabase(at: db, timestamps: timestamps, amperage: amperage)
    try run("/usr/bin/gzip", ["-f", db.path])
    try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: db.path + ".gz")
}

private final class Fixture {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("powerbar-\(UUID().uuidString)")
    var batteryLife: URL { root.appendingPathComponent("BatteryLife") }
    var archives: URL { batteryLife.appendingPathComponent("Archives") }
    var cache: URL { root.appendingPathComponent("Cache") }

    init() throws {
        try FileManager.default.createDirectory(at: archives, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    func store() -> PowerlogStore { PowerlogStore(batteryLifeDirectory: batteryLife, cacheDirectory: cache) }
}

/// Sets a nanosecond modification time, as the OS stamps archives; Foundation keeps only microseconds.
private func setNanosecondModificationTime(_ url: URL, seconds: Int, nanoseconds: Int) {
    var times = [timespec(tv_sec: seconds, tv_nsec: nanoseconds), timespec(tv_sec: seconds, tv_nsec: nanoseconds)]
    #expect(utimensat(AT_FDCWD, url.path, &times, 0) == 0)
}

@Suite struct PowerlogStoreTests {
    @Test func readsBatteryRowsSkippingIncompleteOnesAndRoundingTimestamps() throws {
        let fixture = try Fixture()
        let db = fixture.root.appendingPathComponent("one.PLSQL")
        try makeDatabase(at: db, timestamps: [100.4, 160.6], amperage: -1500)
        let rows = try PowerlogDatabase.batteryRows(at: db, access: .readOnly)
        #expect(rows == [
            BatteryRow(timestamp: 100, voltageMillivolts: 10000, amperageMilliamps: -1500, adapterPowerMilliwatts: 0),
            BatteryRow(timestamp: 161, voltageMillivolts: 10000, amperageMilliamps: -1500, adapterPowerMilliwatts: 0),
        ])
    }

    @Test func mergesArchivesWithCurrentAndCurrentWinsOverlaps() async throws {
        let fixture = try Fixture()
        try makeArchive(in: fixture.archives, name: "powerlog_a.PLSQL", timestamps: [0, 60], amperage: -1000, modified: Date(timeIntervalSince1970: 1000))
        try makeArchive(in: fixture.archives, name: "powerlog_b.PLSQL", timestamps: [120], amperage: -1000, modified: Date(timeIntervalSince1970: 1000))
        try makeDatabase(at: fixture.batteryLife.appendingPathComponent("CurrentPowerlog.PLSQL"), timestamps: [60, 180], amperage: -2000)

        let rows = try await fixture.store().loadRows()
        #expect(rows.map(\.timestamp) == [0, 60, 120, 180])
        #expect(rows.map(\.amperageMilliamps) == [-1000, -2000, -1000, -2000])
    }

    @Test func decompressesAnArchiveOnlyWhenItIsNewOrChanged() async throws {
        let fixture = try Fixture()
        let modified = Date(timeIntervalSince1970: 1000)
        try makeArchive(in: fixture.archives, name: "powerlog_a.PLSQL", timestamps: [0], amperage: -1000, modified: modified)
        try makeDatabase(at: fixture.batteryLife.appendingPathComponent("CurrentPowerlog.PLSQL"), timestamps: [600], amperage: -1000)
        _ = try await fixture.store().loadRows()

        let cached = fixture.cache.appendingPathComponent("powerlog_a.PLSQL")
        try FileManager.default.removeItem(at: cached)
        try makeDatabase(at: cached, timestamps: [0], amperage: -3000)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: cached.path)
        #expect(try await fixture.store().loadRows().first?.amperageMilliamps == -3000)

        try makeArchive(in: fixture.archives, name: "powerlog_a.PLSQL", timestamps: [0], amperage: -4000, modified: Date(timeIntervalSince1970: 2000))
        #expect(try await fixture.store().loadRows().first?.amperageMilliamps == -4000)
    }

    @Test func reusesTheCacheForAnArchiveStampedWithNanoseconds() async throws {
        let fixture = try Fixture()
        try makeArchive(in: fixture.archives, name: "powerlog_a.PLSQL", timestamps: [0], amperage: -1000, modified: Date())
        setNanosecondModificationTime(fixture.archives.appendingPathComponent("powerlog_a.PLSQL.gz"), seconds: 1_793_141_524, nanoseconds: 353_546_126)
        try makeDatabase(at: fixture.batteryLife.appendingPathComponent("CurrentPowerlog.PLSQL"), timestamps: [600], amperage: -1000)
        _ = try await fixture.store().loadRows()

        let cached = fixture.cache.appendingPathComponent("powerlog_a.PLSQL")
        let stamp = try #require(try FileManager.default.attributesOfItem(atPath: cached.path)[.modificationDate] as? Date)
        try FileManager.default.removeItem(at: cached)
        try makeDatabase(at: cached, timestamps: [0], amperage: -3000)
        try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: cached.path)
        #expect(try await fixture.store().loadRows().first?.amperageMilliamps == -3000)
    }

    @Test func prunesCacheFilesWhoseArchiveIsGone() async throws {
        let fixture = try Fixture()
        try makeArchive(in: fixture.archives, name: "powerlog_a.PLSQL", timestamps: [0], amperage: -1000, modified: Date(timeIntervalSince1970: 1000))
        try makeDatabase(at: fixture.batteryLife.appendingPathComponent("CurrentPowerlog.PLSQL"), timestamps: [600], amperage: -1000)
        let store = fixture.store()
        _ = try await store.loadRows()
        try FileManager.default.removeItem(at: fixture.archives.appendingPathComponent("powerlog_a.PLSQL.gz"))

        #expect(try await store.loadRows().map(\.timestamp) == [600])
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.cache.path).isEmpty)
    }

    @Test func corruptArchiveIsAGunzipErrorAndLeavesNoCacheFile() async throws {
        let fixture = try Fixture()
        try Data("not gzip".utf8).write(to: fixture.archives.appendingPathComponent("powerlog_a.PLSQL.gz"))
        try makeDatabase(at: fixture.batteryLife.appendingPathComponent("CurrentPowerlog.PLSQL"), timestamps: [600], amperage: -1000)
        await #expect {
            try await fixture.store().loadRows()
        } throws: { error in
            guard case PowerlogError.gunzip = error else { return false }
            return true
        }
        #expect(!FileManager.default.fileExists(atPath: fixture.cache.appendingPathComponent("powerlog_a.PLSQL").path))
    }

    @Test func missingArchivesDirectoryIsAFileError() async throws {
        let fixture = try Fixture()
        try FileManager.default.removeItem(at: fixture.archives)
        try makeDatabase(at: fixture.batteryLife.appendingPathComponent("CurrentPowerlog.PLSQL"), timestamps: [600], amperage: -1000)
        await #expect {
            try await fixture.store().loadRows()
        } throws: { error in
            guard case PowerlogError.file(let path, _) = error else { return false }
            return path == fixture.archives.path
        }
    }

    @Test func missingCurrentDatabaseIsAnError() async throws {
        let fixture = try Fixture()
        await #expect(throws: PowerlogError.self) {
            try await fixture.store().loadRows()
        }
    }
}
