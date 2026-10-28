/// One battery sample from the powerlog `PLBatteryAgent_EventBackward_Battery` table.
public struct BatteryRow: Sendable, Equatable {
    public let timestamp: Int
    public let voltageMillivolts: Double
    /// Signed: positive while the battery charges.
    public let amperageMilliamps: Double
    public let adapterPowerMilliwatts: Double

    public init(timestamp: Int, voltageMillivolts: Double, amperageMilliamps: Double, adapterPowerMilliwatts: Double) {
        self.timestamp = timestamp
        self.voltageMillivolts = voltageMillivolts
        self.amperageMilliamps = amperageMilliamps
        self.adapterPowerMilliwatts = adapterPowerMilliwatts
    }

    /// Positive while the battery charges, negative while it drains.
    public var batteryFlowWatts: Double { voltageMillivolts * amperageMilliamps / 1e6 }

    /// What the charger delivers plus what the battery gives up.
    public var systemLoadWatts: Double { adapterPowerMilliwatts / 1000 - batteryFlowWatts }
}
