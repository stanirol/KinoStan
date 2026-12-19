import Foundation

struct RowerMetrics: Equatable {
    var strokesPerMinute: Int?
    var strokeCount: Int?
    var paceSecondsPer500m: Double?
    var powerWatts: Int?
    var distanceMeters: Int?
    var elapsedSeconds: Int?
}

enum FTMSRowerParser {
    /// Rowing Machine Data (0x2AD1). Bit 0 = 0 means stroke rate and count are present.
    static func parse(_ data: Data) -> RowerMetrics? {
        let bytes = [UInt8](data)
        guard bytes.count >= 2 else { return nil }
        let flags = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
        var offset = 2
        var result = RowerMetrics()
        if flags & 0x0001 == 0 {
            guard let rate = u8(bytes, &offset), let count = u16(bytes, &offset) else { return nil }
            result.strokesPerMinute = Int(rate)
            result.strokeCount = Int(count)
        }
        if flags & 0x0002 != 0 { offset += 1 } // Average Stroke Rate
        if flags & 0x0004 != 0 {
            guard let distance = u24(bytes, &offset) else { return nil }
            result.distanceMeters = Int(distance)
        }
        if flags & 0x0008 != 0 {
            guard let pace = u16(bytes, &offset) else { return nil }
            result.paceSecondsPer500m = Double(pace) / 10.0
        }
        if flags & 0x0020 != 0 {
            guard let power = i16(bytes, &offset) else { return nil }
            result.powerWatts = Int(power)
        }
        if flags & 0x0040 != 0 { offset += 2 } // Average Power
        if flags & 0x0080 != 0 { offset += 2 } // Resistance Level (sint16)
        if flags & 0x0100 != 0 { offset += 5 } // Expended Energy: uint16 + uint16 + uint8
        if flags & 0x0200 != 0 { offset += 1 } // Heart Rate
        if flags & 0x0400 != 0 { offset += 1 } // Metabolic Equivalent
        if flags & 0x0800 != 0 {
            guard let elapsed = u16(bytes, &offset) else { return nil }
            result.elapsedSeconds = Int(elapsed)
        }
        return offset <= bytes.count ? result : nil
    }

    private static func u8(_ bytes: [UInt8], _ offset: inout Int) -> UInt8? {
        guard offset < bytes.count else { return nil }
        defer { offset += 1 }
        return bytes[offset]
    }

    private static func u16(_ bytes: [UInt8], _ offset: inout Int) -> UInt16? {
        guard offset + 2 <= bytes.count else { return nil }
        defer { offset += 2 }
        return UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func i16(_ bytes: [UInt8], _ offset: inout Int) -> Int16? {
        guard let raw = u16(bytes, &offset) else { return nil }
        return Int16(bitPattern: raw)
    }

    private static func u24(_ bytes: [UInt8], _ offset: inout Int) -> UInt32? {
        guard offset + 3 <= bytes.count else { return nil }
        defer { offset += 3 }
        return UInt32(bytes[offset]) | (UInt32(bytes[offset + 1]) << 8) | (UInt32(bytes[offset + 2]) << 16)
    }
}
