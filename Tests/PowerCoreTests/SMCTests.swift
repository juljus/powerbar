import Testing
@testable import PowerCore

@Suite struct FourCCTests {
    @Test func encodesBigEndianASCII() {
        #expect(FourCC.encode("PSTR") == 0x5053_5452)
    }

    @Test func decodesBackToTheKey() {
        #expect(FourCC.decode(0x666C_7420) == "flt ")
        #expect(FourCC.decode(FourCC.encode("PDTR")) == "PDTR")
    }
}

@Suite struct SMCDecodeTests {
    @Test func keyDataMatchesTheUserClientLayout() {
        #expect(MemoryLayout<SMCKeyData>.stride == 80)
        #expect(MemoryLayout<SMCKeyData>.offset(of: \.keyInfo) == 28)
        #expect(MemoryLayout<SMCKeyData>.offset(of: \.result) == 40)
        #expect(MemoryLayout<SMCKeyData>.offset(of: \.status) == 41)
        #expect(MemoryLayout<SMCKeyData>.offset(of: \.command) == 42)
        #expect(MemoryLayout<SMCKeyData>.offset(of: \.data32) == 44)
        #expect(MemoryLayout<SMCKeyData>.offset(of: \.bytes) == 48)
    }

    @Test func float32IsLittleEndian() throws {
        let bytes = withUnsafeBytes(of: Float32(7.07).bitPattern.littleEndian) { Array($0) }
        #expect(try SMCDecode.value(bytes, as: .float32, key: "PSTR") == Double(Float32(7.07)))
    }

    @Test func signed16IsLittleEndian() throws {
        let bytes = withUnsafeBytes(of: Int16(-811).littleEndian) { Array($0) }
        #expect(try SMCDecode.value(bytes, as: .signed16, key: "B0AC") == -811)
    }

    @Test func unsigned16IsLittleEndian() throws {
        let bytes = withUnsafeBytes(of: UInt16(11432).littleEndian) { Array($0) }
        #expect(try SMCDecode.value(bytes, as: .unsigned16, key: "B0AV") == 11432)
    }

    @Test func nonFiniteValueIsAnError() {
        let bytes = withUnsafeBytes(of: Float32.nan.bitPattern.littleEndian) { Array($0) }
        #expect(throws: SMCError.notFinite(key: "PSTR")) {
            try SMCDecode.value(bytes, as: .float32, key: "PSTR")
        }
    }

    @Test func sizeMustMatchTheType() {
        #expect(throws: SMCError.unexpectedSize(key: "PSTR", size: 2, expected: 4)) {
            try SMCDecode.value([0, 0], as: .float32, key: "PSTR")
        }
        #expect(throws: SMCError.unexpectedSize(key: "B0AC", size: 4, expected: 2)) {
            try SMCDecode.value([0, 0, 0, 0], as: .signed16, key: "B0AC")
        }
    }

    @Test func valueTypesMatchTheirSMCTypeCodes() {
        #expect(SMCValueType.float32.code == "flt ")
        #expect(SMCValueType.signed16.code == "si16")
        #expect(SMCValueType.unsigned16.code == "ui16")
    }
}

@Suite struct RollingMeanTests {
    private let start = ContinuousClock.now

    private func at(_ seconds: Double) -> ContinuousClock.Instant {
        start.advanced(by: .seconds(seconds))
    }

    @Test func meanOfSamplesInsideTheWindow() {
        var window = RollingMean(window: .seconds(3))
        _ = window.add(6, at: at(0))
        _ = window.add(9, at: at(1))
        #expect(window.add(12, at: at(2)) == 9)
    }

    @Test func samplesOlderThanTheWindowDrop() {
        var window = RollingMean(window: .seconds(3))
        for (second, watts) in [(0.0, 100.0), (1, 6), (2, 9)] {
            _ = window.add(watts, at: at(second))
        }
        #expect(window.add(12, at: at(3)) == 9)
    }

    @Test func aGapLeavesOnlyTheNewSample() {
        var window = RollingMean(window: .seconds(3))
        _ = window.add(50, at: at(0))
        _ = window.add(50, at: at(1))
        #expect(window.add(7, at: at(30)) == 7)
    }
}

@Suite struct RetryGateTests {
    private let start = ContinuousClock.now

    private func at(_ seconds: Double) -> ContinuousClock.Instant {
        start.advanced(by: .seconds(seconds))
    }

    @Test func aSingleFailureRetriesRightAway() {
        var gate = RetryGate(backoff: .seconds(30))
        #expect(gate.allows(at: at(0)))
        gate.failed(at: at(0))
        #expect(gate.allows(at: at(1)))
    }

    @Test func repeatedFailuresWaitForTheBackoff() {
        var gate = RetryGate(backoff: .seconds(30))
        gate.failed(at: at(0))
        gate.failed(at: at(1))
        #expect(!gate.allows(at: at(2)))
        #expect(!gate.allows(at: at(30)))
        #expect(gate.allows(at: at(31)))
    }

    @Test func successResetsTheBackoff() {
        var gate = RetryGate(backoff: .seconds(30))
        gate.failed(at: at(0))
        gate.failed(at: at(1))
        gate.succeeded()
        gate.failed(at: at(2))
        #expect(gate.allows(at: at(3)))
    }
}
