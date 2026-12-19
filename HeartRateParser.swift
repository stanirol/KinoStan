import Foundation

struct HeartRateMeasurement: Equatable {
    let beatsPerMinute: Int
    let usesUInt16: Bool
    let rrIntervalsSeconds: [Double]
}

enum HeartRateParser {
    static func parse(_ data: Data) -> HeartRateMeasurement? {
        let b = [UInt8](data)
        guard b.count >= 2 else { return nil }
        let flags = b[0]
        let wide = flags & 0x01 != 0
        var offset = 1
        let bpm: Int
        if wide {
            guard offset + 2 <= b.count else { return nil }
            bpm = Int(UInt16(b[offset]) | UInt16(b[offset + 1]) << 8)
            offset += 2
        } else {
            bpm = Int(b[offset])
            offset += 1
        }
        if flags & 0x08 != 0 {
            guard offset + 2 <= b.count else { return nil }
            offset += 2
        }
        var rr: [Double] = []
        if flags & 0x10 != 0 {
            while offset + 2 <= b.count {
                let raw = UInt16(b[offset]) | UInt16(b[offset + 1]) << 8
                rr.append(Double(raw) / 1024.0)
                offset += 2
            }
        }
        return HeartRateMeasurement(beatsPerMinute: bpm, usesUInt16: wide, rrIntervalsSeconds: rr)
    }
}
