import Foundation
import Combine

struct BLELogEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let direction: String
    let bytes: [UInt8]

    var hex: String { bytes.map { String(format: "%02X", $0) }.joined(separator: " ") }
}

@MainActor
final class BLELogger: ObservableObject {
    @Published private(set) var entries: [BLELogEntry] = []
    private let capacity: Int

    init(capacity: Int = 250) { self.capacity = max(1, capacity) }

    func recordTX(_ data: Data) { append("TX", data) }
    func recordRX(_ data: Data) { append("RX", data) }
    func clear() { entries.removeAll(keepingCapacity: true) }

    private func append(_ direction: String, _ data: Data) {
        entries.append(BLELogEntry(timestamp: .now, direction: direction, bytes: Array(data)))
        if entries.count > capacity { entries.removeFirst(entries.count - capacity) }
    }
}
