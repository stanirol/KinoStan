import Foundation
import SwiftData

@Model
final class WorkoutSession {
    var startedAt: Date
    var deviceName: String
    var durationSeconds: Int

    init(startedAt: Date = .now, deviceName: String = "", durationSeconds: Int = 0) {
        self.startedAt = startedAt
        self.deviceName = deviceName
        self.durationSeconds = durationSeconds
    }
}
