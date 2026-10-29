import IOKit

public enum SMCError: Error, Equatable, CustomStringConvertible {
    case serviceNotFound
    case open(code: kern_return_t)
    case call(key: String, code: kern_return_t)
    case result(key: String, code: UInt8)
    case unexpectedType(key: String, type: String)
    case unexpectedSize(key: String, size: Int)
    case notFinite(key: String)

    public var description: String {
        switch self {
        case .serviceNotFound: "IOKit service AppleSMC not found"
        case .open(let code): "Cannot open AppleSMC: IOServiceOpen returned \(hex(code))"
        case .call(let key, let code): "SMC key \(key): IOConnectCallStructMethod returned \(hex(code))"
        case .result(let key, let code): "SMC key \(key): SMC result \(code)"
        case .unexpectedType(let key, let type): "SMC key \(key) has type \"\(type)\", expected \"flt \""
        case .unexpectedSize(let key, let size): "SMC key \(key) has \(size) bytes, expected 4"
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

public enum SMCDecode {
    public static func float32(_ bytes: [UInt8], key: String) throws(SMCError) -> Float32 {
        guard bytes.count == 4 else { throw .unexpectedSize(key: key, size: bytes.count) }
        let bits = bytes.reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        let value = Float32(bitPattern: bits)
        guard value.isFinite else { throw .notFinite(key: key) }
        return value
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
public struct SMCFloatKey: Sendable {
    let name: String
    let code: UInt32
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

    public func float32Key(_ name: String) throws(SMCError) -> SMCFloatKey {
        var input = SMCKeyData()
        input.key = FourCC.encode(name)
        input.command = SMCKeyData.readKeyInfo
        let info = try call(input, key: name).keyInfo
        let type = FourCC.decode(info.dataType)
        guard type == "flt " else { throw .unexpectedType(key: name, type: type) }
        guard info.dataSize == 4 else { throw .unexpectedSize(key: name, size: Int(info.dataSize)) }
        return SMCFloatKey(name: name, code: input.key)
    }

    public func read(_ key: SMCFloatKey) throws(SMCError) -> Float32 {
        var input = SMCKeyData()
        input.key = key.code
        input.keyInfo.dataSize = 4
        input.command = SMCKeyData.readBytes
        let output = try call(input, key: key.name)
        let bytes = withUnsafeBytes(of: output.bytes) { Array($0.prefix(4)) }
        return try SMCDecode.float32(bytes, key: key.name)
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

/// Total system power from the SMC `PSTR` key, averaged over the last 3 s.
public final class SystemPowerMeter {
    private static let key = "PSTR"

    private var source: (connection: SMCConnection, key: SMCFloatKey)?
    private var window = RollingMean(window: .seconds(3))
    private var retry = RetryGate(backoff: .seconds(30))
    private var lastError: SMCError?

    public init() {}

    /// Reads `PSTR` once. A failure drops the connection; it is reopened on the next sample,
    /// then only every 30 s while failures persist, reporting the last error in between.
    public func sample() -> Result<Double, SMCError> {
        let now = ContinuousClock.now
        if let lastError, !retry.allows(at: now) {
            return .failure(lastError)
        }
        do {
            let source = try connected()
            let watts = try source.connection.read(source.key)
            retry.succeeded()
            lastError = nil
            return .success(window.add(Double(watts), at: now))
        } catch {
            source = nil
            retry.failed(at: now)
            lastError = error
            return .failure(error)
        }
    }

    public func close() {
        source = nil
    }

    private func connected() throws(SMCError) -> (connection: SMCConnection, key: SMCFloatKey) {
        if let source { return source }
        let connection = try SMCConnection()
        let opened = (connection, try connection.float32Key(Self.key))
        source = opened
        return opened
    }
}
