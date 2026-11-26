import IOKit

public enum SMCError: Error, Equatable, CustomStringConvertible {
    case serviceNotFound
    case open(code: kern_return_t)
    case call(key: String, code: kern_return_t)
    case result(key: String, code: UInt8)
    case unexpectedType(key: String, type: String, expected: String)
    case unexpectedSize(key: String, size: Int, expected: Int)
    case notFinite(key: String)

    public var description: String {
        switch self {
        case .serviceNotFound: "IOKit service AppleSMC not found"
        case .open(let code): "Cannot open AppleSMC: IOServiceOpen returned \(hex(code))"
        case .call(let key, let code): "SMC key \(key): IOConnectCallStructMethod returned \(hex(code))"
        case .result(let key, let code): "SMC key \(key): SMC result \(code)"
        case .unexpectedType(let key, let type, let expected): "SMC key \(key) has type \"\(type)\", expected \"\(expected)\""
        case .unexpectedSize(let key, let size, let expected): "SMC key \(key) has \(size) bytes, expected \(expected)"
        case .notFinite(let key): "SMC key \(key) is not a finite number"
        }
    }
}

private func hex(_ code: kern_return_t) -> String {
    "0x" + String(UInt32(bitPattern: code), radix: 16)
}

/// SMC keys and types are four ASCII characters packed big-endian into a UInt32.
public enum FourCC {
    public static func encode(_ text: String) -> UInt32 {
        text.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }

    public static func decode(_ code: UInt32) -> String {
        String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, as: UTF8.self)
    }
}

/// The SMC value types PowerBar reads; Apple Silicon stores them little-endian.
public enum SMCValueType: Sendable {
    case float32
    case signed16
    case unsigned16

    public var code: String {
        switch self {
        case .float32: "flt "
        case .signed16: "si16"
        case .unsigned16: "ui16"
        }
    }

    public var size: Int {
        switch self {
        case .float32: 4
        case .signed16, .unsigned16: 2
        }
    }
}

public enum SMCDecode {
    public static func value(_ bytes: [UInt8], as type: SMCValueType, key: String) throws(SMCError) -> Double {
        guard bytes.count == type.size else { throw .unexpectedSize(key: key, size: bytes.count, expected: type.size) }
        let bits = bytes.reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        switch type {
        case .float32:
            let value = Float32(bitPattern: bits)
            guard value.isFinite else { throw .notFinite(key: key) }
            return Double(value)
        case .signed16:
            return Double(Int16(truncatingIfNeeded: bits))
        case .unsigned16:
            return Double(UInt16(truncatingIfNeeded: bits))
        }
    }
}

/// The AppleSMC user client's parameter block; its layout must stay at 80 bytes.
struct SMCKeyData {
    struct Version { var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0, release: UInt16 = 0 }
    struct PowerLimit { var version: UInt16 = 0, length: UInt16 = 0, cpu: UInt32 = 0, gpu: UInt32 = 0, memory: UInt32 = 0 }
    struct KeyInfo { var dataSize: UInt32 = 0, dataType: UInt32 = 0, dataAttributes: UInt8 = 0 }

    static let readKeyInfo: UInt8 = 9
    static let readBytes: UInt8 = 5

    var key: UInt32 = 0
    var version = Version()
    var powerLimit = PowerLimit()
    var keyInfo = KeyInfo()
    // Lands in KeyInfo's tail padding (size 9, stride 12), so `result` sits at offset 40 as in the C struct.
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var command: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: (
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
    ) = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
}

/// A key whose type was checked once, so each read is a single SMC call.
public struct SMCKey: Sendable {
    let name: String
    let code: UInt32
    let type: SMCValueType
}

/// An open AppleSMC user client; closed on deinit.
public final class SMCConnection {
    private static let structMethodSelector: UInt32 = 2

    private let connection: io_connect_t

    public init() throws(SMCError) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != IO_OBJECT_NULL else { throw .serviceNotFound }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        let code = IOServiceOpen(service, mach_task_self_, 0, &connection)
        guard code == kIOReturnSuccess else { throw .open(code: code) }
        self.connection = connection
    }

    deinit {
        IOServiceClose(connection)
    }

    public func key(_ name: String, _ type: SMCValueType) throws(SMCError) -> SMCKey {
        var input = SMCKeyData()
        input.key = FourCC.encode(name)
        input.command = SMCKeyData.readKeyInfo
        let info = try call(input, key: name).keyInfo
        let actual = FourCC.decode(info.dataType)
        guard actual == type.code else { throw .unexpectedType(key: name, type: actual, expected: type.code) }
        guard info.dataSize == type.size else { throw .unexpectedSize(key: name, size: Int(info.dataSize), expected: type.size) }
        return SMCKey(name: name, code: input.key, type: type)
    }

    public func read(_ key: SMCKey) throws(SMCError) -> Double {
        var input = SMCKeyData()
        input.key = key.code
        input.keyInfo.dataSize = UInt32(key.type.size)
        input.command = SMCKeyData.readBytes
        let output = try call(input, key: key.name)
        let bytes = withUnsafeBytes(of: output.bytes) { Array($0.prefix(key.type.size)) }
        return try SMCDecode.value(bytes, as: key.type, key: key.name)
    }

    private func call(_ input: SMCKeyData, key: String) throws(SMCError) -> SMCKeyData {
        var input = input
        var output = SMCKeyData()
        var outputSize = MemoryLayout<SMCKeyData>.stride
        let code = IOConnectCallStructMethod(
            connection, Self.structMethodSelector, &input, MemoryLayout<SMCKeyData>.stride, &output, &outputSize
        )
        guard code == kIOReturnSuccess else { throw .call(key: key, code: code) }
        guard output.result == 0 else { throw .result(key: key, code: output.result) }
        return output
    }
}

/// The SMC's power keys, refreshed by the SMC once per second.
private struct SMCPowerKeys {
    let connection: SMCConnection
    /// Total system power.
    let system: SMCKey
    /// Power coming in from the charger.
    let chargerInput: SMCKey
    /// Battery current in mA, negative while discharging.
    let batteryCurrent: SMCKey
    /// Battery voltage in mV.
    let batteryVoltage: SMCKey

    init() throws(SMCError) {
        connection = try SMCConnection()
        system = try connection.key("PSTR", .float32)
        chargerInput = try connection.key("PDTR", .float32)
        batteryCurrent = try connection.key("B0AC", .signed16)
        batteryVoltage = try connection.key("B0AV", .unsigned16)
    }

    func read() throws(SMCError) -> SMCPowerReading {
        SMCPowerReading(
            systemWatts: try connection.read(system),
            chargerInputWatts: try connection.read(chargerInput),
            batteryMilliamps: try connection.read(batteryCurrent),
            batteryMillivolts: try connection.read(batteryVoltage)
        )
    }
}

/// Reads the SMC power keys and smooths them over the last 3 s.
public final class PowerMeter {
    private var keys: SMCPowerKeys?
    private var smoother = PowerSmoother()
    private var retry = RetryGate(backoff: .seconds(30))
    private var lastError: SMCError?

    public init() {}

    /// Reads the keys once. A failure drops the connection; it is reopened on the next sample,
    /// then only every 30 s while failures persist, reporting the last error in between.
    public func sample() -> Result<PowerSample, SMCError> {
        let now = ContinuousClock.now
        if let lastError, !retry.allows(at: now) {
            return .failure(lastError)
        }
        do {
            let keys = try connected()
            let reading = try keys.read()
            retry.succeeded()
            lastError = nil
            return .success(smoother.add(reading, at: now))
        } catch {
            keys = nil
            retry.failed(at: now)
            lastError = error
            return .failure(error)
        }
    }

    public func close() {
        keys = nil
    }

    private func connected() throws(SMCError) -> SMCPowerKeys {
        if let keys { return keys }
        let opened = try SMCPowerKeys()
        keys = opened
        return opened
    }
}
