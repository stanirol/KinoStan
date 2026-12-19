import CoreBluetooth
import Foundation

enum FTMSConstants {
    static let fitnessMachineService = CBUUID(string: "1826")
    static let fitnessMachineFeature = CBUUID(string: "2ACC")
    static let rowerData = CBUUID(string: "2AD1")
    static let trainingStatus = CBUUID(string: "2AD3")
    static let trainingStatusDeprecatedAlias = CBUUID(string: "2AD2") // alias requested in step scope; standard FTMS assigns Indoor Bike Data here
    static let resistanceLevelRange = CBUUID(string: "2AD6")
    static let powerRange = CBUUID(string: "2AD8")
    static let controlPoint = CBUUID(string: "2AD9")
    static let status = CBUUID(string: "2ADA")
    static let heartRate = CBUUID(string: "180D")
    static let heartRateMeasurementValue = CBUUID(string: "2A37")
    static let supportedResistanceLevelRange = CBUUID(string: "2AD6")
    static let supportedPowerRange = CBUUID(string: "2AD8")
    static let fitnessMachineControlPoint = CBUUID(string: "2AD9")
    static let fitnessMachineStatus = CBUUID(string: "2ADA")
    static let heartRateService = CBUUID(string: "180D")
    static let heartRateMeasurement = CBUUID(string: "2A37")
    static let indoorBikeData = CBUUID(string: "2AD2")
}
