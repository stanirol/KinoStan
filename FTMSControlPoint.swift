import Foundation

struct FTMSControlResponse: Equatable {
    let requestOpcode: UInt8
    let resultCode: UInt8
}

@MainActor
final class FTMSControlPoint {
    static let requestControl: UInt8 = 0x00
    static let startOrResume: UInt8 = 0x07
    static let setTargetResistance: UInt8 = 0x04
    static let setTargetPower: UInt8 = 0x05

    private(set) var controlGranted = false
    private(set) var pendingOpcode: UInt8?
    private(set) var queuedCommands: [[UInt8]] = []

    func requestControl() -> Data {
        pendingOpcode = Self.requestControl
        return Data([Self.requestControl])
    }

    func startOrResume() -> Data? {
        guard controlGranted else { return nil }
        return Data([Self.startOrResume])
    }

    func targetResistance(_ value: Int16) -> Data? {
        guard controlGranted else { return nil }
        let bits = UInt16(bitPattern: value)
        return Data([Self.setTargetResistance, UInt8(bits & 0xFF), UInt8(bits >> 8)])
    }

    func targetPower(_ watts: Int16) -> Data? {
        guard controlGranted else { return nil }
        let bits = UInt16(bitPattern: watts)
        return Data([Self.setTargetPower, UInt8(bits & 0xFF), UInt8(bits >> 8)])
    }

    func enqueue(_ command: Data) { queuedCommands.append(Array(command)) }

    func consumeResponse(_ data: Data) -> FTMSControlResponse? {
        let b = [UInt8](data)
        guard b.count >= 3, b[0] == 0x80 else { return nil }
        let response = FTMSControlResponse(requestOpcode: b[1], resultCode: b[2])
        if pendingOpcode == response.requestOpcode {
            pendingOpcode = nil
            if response.requestOpcode == Self.requestControl {
                controlGranted = response.resultCode == 0x01
            }
        }
        return response
    }

    func takeNextQueuedCommand() -> Data? {
        guard controlGranted, pendingOpcode == nil, !queuedCommands.isEmpty else { return nil }
        let next = queuedCommands.removeFirst()
        guard !next.isEmpty else { return nil }
        pendingOpcode = next[0]
        return Data(next)
    }
}
