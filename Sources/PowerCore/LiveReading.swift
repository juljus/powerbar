import Foundation
import IOKit

public enum LiveReadingError: Error, Equatable, CustomStringConvertible {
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

public struct Charger: Sendable, Equatable {
    public let ratedWatts: Int
    public let name: String?
    /// What the charger delivers right now.
    public let inputWatts: Double

    public init(ratedWatts: Int, name: String?, inputWatts: Double) {
        self.ratedWatts = ratedWatts
        self.name = name
        self.inputWatts = inputWatts
    }
}

public struct LiveReading: Sendable, Equatable {
    /// The battery gives up more than this while plugged in before it counts as draining.
    static let drainThresholdWatts = 1.0
    static let propertyKeys = ["PowerTelemetryData", "AdapterDetails", "ExternalConnected", "CurrentCapacity", "Voltage", "InstantAmperage"]

    public let systemLoadWatts: Double
    public let batteryPercent: Int
    /// Positive while the battery charges, negative while it drains.
    public let batteryFlowWatts: Double
    /// Nil when unplugged.
    public let charger: Charger?

    public var isDrainingOnCharger: Bool { charger != nil && batteryFlowWatts < -Self.drainThresholdWatts }

    /// `properties` are `AppleSmartBattery` registry properties.
    public init(properties: [String: Any]) throws(LiveReadingError) {
        let telemetry: [String: Any] = try Self.value(properties, "PowerTelemetryData")
        let systemLoad: NSNumber = try Self.value(telemetry, "SystemLoad", path: "PowerTelemetryData.")
        let voltage: NSNumber = try Self.value(properties, "Voltage")
        // A signed 64-bit value; `int64Value` undoes the unsigned wrap-around some readers show.
        let amperage: NSNumber = try Self.value(properties, "InstantAmperage")
        let percent: NSNumber = try Self.value(properties, "CurrentCapacity")
        let external: Bool = try Self.value(properties, "ExternalConnected")

        systemLoadWatts = systemLoad.doubleValue / 1000
        batteryPercent = percent.intValue
        batteryFlowWatts = voltage.doubleValue * Double(amperage.int64Value) / 1e6
        guard external else {
            charger = nil
            return
        }
        let adapter: [String: Any] = try Self.value(properties, "AdapterDetails")
        let watts: NSNumber = try Self.value(adapter, "Watts", path: "AdapterDetails.")
        let powerIn: NSNumber = try Self.value(telemetry, "SystemPowerIn", path: "PowerTelemetryData.")
        charger = Charger(
            ratedWatts: watts.intValue,
            name: try Self.optionalValue(adapter, "Description", path: "AdapterDetails."),
            inputWatts: powerIn.doubleValue / 1000
        )
    }

    private static func value<T>(_ dict: [String: Any], _ key: String, path: String = "") throws(LiveReadingError) -> T {
        guard let value: T = try optionalValue(dict, key, path: path) else { throw .missing(path + key) }
        return value
    }

    private static func optionalValue<T>(_ dict: [String: Any], _ key: String, path: String) throws(LiveReadingError) -> T? {
        guard let raw = dict[key] else { return nil }
        guard let value = raw as? T else { throw .wrongType(path + key) }
        return value
    }
}

/// Holds the `AppleSmartBattery` registry entry for repeated reads.
public final class BatteryService {
    private let service: io_service_t

    public init() throws(LiveReadingError) {
        service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else { throw .serviceNotFound }
    }

    deinit {
        IOObjectRelease(service)
    }

    public func read() throws(LiveReadingError) -> LiveReading {
        var properties: [String: Any] = [:]
        for key in LiveReading.propertyKeys {
            properties[key] = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        return try LiveReading(properties: properties)
    }
}
