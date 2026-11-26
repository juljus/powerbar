import Foundation
import IOKit

public enum GaugeError: Error, Equatable, CustomStringConvertible {
    case serviceNotFound
    case missing(String)
    case wrongType(String)

    public var description: String {
        switch self {
        case .serviceNotFound: "IOKit service AppleSmartBattery not found"
        case .missing(let key): "AppleSmartBattery has no \(key)"
        case .wrongType(let key): "AppleSmartBattery \(key) has an unexpected type"
        }
    }
}

public struct Adapter: Sendable, Equatable {
    public let ratedWatts: Int
    public let name: String?

    public init(ratedWatts: Int, name: String?) {
        self.ratedWatts = ratedWatts
        self.name = name
    }
}

/// What only the battery gauge knows. The gauge publishes every 60 s on battery, so these lag.
public struct GaugeReading: Sendable, Equatable {
    static let propertyKeys = ["AdapterDetails", "ExternalConnected", "CurrentCapacity"]

    public let batteryPercent: Int
    /// Nil while the gauge sees no charger.
    public let adapter: Adapter?

    public init(batteryPercent: Int, adapter: Adapter?) {
        self.batteryPercent = batteryPercent
        self.adapter = adapter
    }

    /// `properties` are `AppleSmartBattery` registry properties.
    public init(properties: [String: Any]) throws(GaugeError) {
        let percent: NSNumber = try Self.value(properties, "CurrentCapacity")
        let external: Bool = try Self.value(properties, "ExternalConnected")
        batteryPercent = percent.intValue
        guard external else {
            adapter = nil
            return
        }
        let details: [String: Any] = try Self.value(properties, "AdapterDetails")
        let watts: NSNumber = try Self.value(details, "Watts", path: "AdapterDetails.")
        adapter = Adapter(
            ratedWatts: watts.intValue,
            name: try Self.optionalValue(details, "Description", path: "AdapterDetails.")
        )
    }

    private static func value<T>(_ dict: [String: Any], _ key: String, path: String = "") throws(GaugeError) -> T {
        guard let value: T = try optionalValue(dict, key, path: path) else { throw .missing(path + key) }
        return value
    }

    private static func optionalValue<T>(_ dict: [String: Any], _ key: String, path: String) throws(GaugeError) -> T? {
        guard let raw = dict[key] else { return nil }
        guard let value = raw as? T else { throw .wrongType(path + key) }
        return value
    }
}

/// Holds the `AppleSmartBattery` registry entry for repeated reads.
public final class BatteryGauge {
    private let service: io_service_t

    public init() throws(GaugeError) {
        service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else { throw .serviceNotFound }
    }

    deinit {
        IOObjectRelease(service)
    }

    public func read() throws(GaugeError) -> GaugeReading {
        var properties: [String: Any] = [:]
        for key in GaugeReading.propertyKeys {
            properties[key] = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        return try GaugeReading(properties: properties)
    }
}
