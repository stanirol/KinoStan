import Foundation

struct FTMSFeatures: Equatable {
    let rawMachineFeatures: UInt32
    let rawTargetSettingFeatures: UInt32
    /// Target Setting Feature bit 2: resistance-level target supported.
    var supportsTargetResistance: Bool { rawTargetSettingFeatures & 0x0000_0004 != 0 }

    static func parse(_ data: Data) -> FTMSFeatures? {
        let bytes = [UInt8](data)
        guard bytes.count >= 8,
              let machine = u32(bytes, 0), let target = u32(bytes, 4) else { return nil }
        return FTMSFeatures(rawMachineFeatures: machine, rawTargetSettingFeatures: target)
    }

    private static func u32(_ b: [UInt8], _ i: Int) -> UInt32? {
        guard i + 4 <= b.count else { return nil }
        return UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24
    }
}

struct ResistanceRange {
    let minimumRaw: Int16
    let maximumRaw: Int16
    let incrementRaw: Int16
    /// Raw integer values, with no resolution assumption.
    let rawValues: (minimum: Double, maximum: Double, increment: Double)
    /// Alternative x10 resolution hypothesis; confirm against actual equipment before control.
    let x10Hypothesis: (minimum: Double, maximum: Double, increment: Double)

    static func parse(_ data: Data) -> ResistanceRange? {
        let b = [UInt8](data)
        guard b.count >= 6 else { return nil }
        let minBits = UInt16(b[0]) | UInt16(b[1]) << 8
        let maxBits = UInt16(b[2]) | UInt16(b[3]) << 8
        let step = Int16(bitPattern: UInt16(b[4]) | UInt16(b[5]) << 8)
        let minimum = Int16(bitPattern: minBits)
        let maximum = Int16(bitPattern: maxBits)
        return ResistanceRange(minimumRaw: minimum, maximumRaw: maximum, incrementRaw: step,
                              rawValues: (Double(minimum), Double(maximum), Double(step)),
                              x10Hypothesis: (Double(minimum) / 10, Double(maximum) / 10, Double(step) / 10))
    }
}
