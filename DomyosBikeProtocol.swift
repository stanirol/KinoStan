import Foundation

enum DomyosBikeProtocol {
    // UNVERIFIED: private-protocol frame layout is a diagnostic hypothesis, not validated against device captures.
    static let header: UInt8 = 0xF0 // UNVERIFIED marker
    static let checksumPlaceholder: UInt8 = 0x00 // UNVERIFIED placeholder; checksum algorithm is unknown.

    /// Build a diagnostic-only sample frame. This method is not wired to automatic or live control.
    static func diagnosticFrame(command: UInt8, payload: [UInt8]) -> Data {
        var body = [header, command] + payload
        body.append(checksumPlaceholder)
        return Data(body)
    }
}
