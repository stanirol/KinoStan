import Foundation

enum DeviceKind: String, CaseIterable, Identifiable {
    case rower = "Rameur"
    case bike = "Vélo"
    case heartRate = "Cardiofréquencemètre"
    var id: String { rawValue }
}
