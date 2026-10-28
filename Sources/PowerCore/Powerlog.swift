import Foundation
import SQLite3

public enum PowerlogError: Error, CustomStringConvertible {
    case sqlite(path: String, message: String)
    case gunzip(path: String, status: Int32, stderr: String)

    public var description: String {
        switch self {
        case .sqlite(let path, let message): "Cannot read powerlog \(path): \(message)"
        case .gunzip(let path, let status, let stderr): "gunzip \(path) exited \(status): \(stderr)"
        }
    }
}

public enum PowerlogDatabase {
    public enum Access {
        /// A live database another process writes.
        case readOnly
        /// A file nothing writes; SQLite then skips locking and the -wal/-shm files.
        case immutable

        var uriQuery: String {
            switch self {
            case .readOnly: "mode=ro"
            case .immutable: "immutable=1"
            }
        }
    }

    static let batteryQuery = """
        select timestamp, Voltage, InstantAmperage, AdapterPower from PLBatteryAgent_EventBackward_Battery
        where timestamp is not null and Voltage is not null and InstantAmperage is not null and AdapterPower is not null
        """

    public static func batteryRows(at url: URL, access: Access) throws(PowerlogError) -> [BatteryRow] {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        let uri = "\(url.absoluteString)?\(access.uriQuery)"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            throw error(db, url)
        }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, batteryQuery, -1, &statement, nil) == SQLITE_OK else {
            throw error(db, url)
        }
        var rows: [BatteryRow] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                rows.append(BatteryRow(
                    timestamp: Int(sqlite3_column_double(statement, 0).rounded(.toNearestOrEven)),
                    voltageMillivolts: sqlite3_column_double(statement, 1),
                    amperageMilliamps: sqlite3_column_double(statement, 2),
                    adapterPowerMilliwatts: sqlite3_column_double(statement, 3)
                ))
            case SQLITE_DONE:
                return rows
            default:
                throw error(db, url)
            }
        }
    }

    private static func error(_ db: OpaquePointer?, _ url: URL) -> PowerlogError {
        .sqlite(path: url.path, message: db.map { String(cString: sqlite3_errmsg($0)) } ?? "out of memory")
    }
}

/// Battery rows from the current powerlog plus its gzipped daily archives.
/// Archives are decompressed into `cacheDirectory` once per archive version and parsed once per process.
public actor PowerlogStore {
    public static let systemBatteryLifeDirectory = URL(fileURLWithPath: "/private/var/db/powerlog/Library/BatteryLife")

    private struct ParsedArchive {
        let modified: Date
        let rows: [BatteryRow]
    }

    private let batteryLifeDirectory: URL
    private let cacheDirectory: URL
    private var parsedArchives: [String: ParsedArchive] = [:]

    public init(batteryLifeDirectory: URL, cacheDirectory: URL) {
        self.batteryLifeDirectory = batteryLifeDirectory
        self.cacheDirectory = cacheDirectory
    }

    /// Sorted rows, one per timestamp.
    public func loadRows() throws -> [BatteryRow] {
        let current = try PowerlogDatabase.batteryRows(
            at: batteryLifeDirectory.appendingPathComponent("CurrentPowerlog.PLSQL"),
            access: .readOnly
        )
        return LoadSeries.merge(try archiveRows() + [current])
    }

    /// Rows per archive, oldest archive first.
    private func archiveRows() throws -> [[BatteryRow]] {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let archives = try fileManager.contentsOfDirectory(
            at: batteryLifeDirectory.appendingPathComponent("Archives"),
            includingPropertiesForKeys: [.contentModificationDateKey]
        )
        .filter { $0.pathExtension == "gz" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        let names = Set(archives.map { $0.deletingPathExtension().lastPathComponent })
        parsedArchives = parsedArchives.filter { names.contains($0.key) }
        for cached in try fileManager.contentsOfDirectory(atPath: cacheDirectory.path) where !names.contains(cached) {
            try fileManager.removeItem(at: cacheDirectory.appendingPathComponent(cached))
        }

        return try archives.map { archive in
            let name = archive.deletingPathExtension().lastPathComponent
            let modified = try archive.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate!
            if let parsed = parsedArchives[name], parsed.modified == modified {
                return parsed.rows
            }
            let cached = cacheDirectory.appendingPathComponent(name)
            if try Self.modificationDate(of: cached).map(Self.microseconds) != Self.microseconds(modified) {
                try Self.gunzip(archive, to: cached, modified: modified)
            }
            let rows = try PowerlogDatabase.batteryRows(at: cached, access: .immutable)
            parsedArchives[name] = ParsedArchive(modified: modified, rows: rows)
            return rows
        }
    }

    /// File timestamps survive a Foundation round trip only to the microsecond.
    private static func microseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1e6).rounded())
    }

    private static func modificationDate(of url: URL) throws -> Date? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
    }

    /// Decompresses next to `destination`, then moves it there stamped with the archive's modification date.
    /// A leftover `.partial` from a failed run is pruned with the other stale cache files.
    private static func gunzip(_ archive: URL, to destination: URL, modified: Date) throws {
        let partial = destination.appendingPathExtension("partial")
        FileManager.default.createFile(atPath: partial.path, contents: nil)
        let output = try FileHandle(forWritingTo: partial)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/gunzip")
        process.arguments = ["-c", archive.path]
        process.standardOutput = output
        let stderr = Pipe()
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()
        try output.close()
        guard process.terminationStatus == 0 else {
            let message = String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw PowerlogError.gunzip(path: archive.path, status: process.terminationStatus, stderr: message)
        }
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: partial.path)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: partial, to: destination)
    }
}
