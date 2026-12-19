import CoreBluetooth
import Foundation
import Combine

struct BLEDevice: Identifiable, Hashable {
    let id: UUID
    let name: String
    let rssi: Int
    var isFavorite: Bool
}

struct BLELiveMetrics {
    var rower = RowerMetrics()
    var heartRate: Int?
}

@MainActor
final class BLEManager: NSObject, ObservableObject {
    @Published private(set) var devices: [BLEDevice] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var isConnected = false
    @Published private(set) var isScanning = false
    @Published private(set) var metrics = BLELiveMetrics()
    @Published private(set) var featureInfo: FTMSFeatures?
    @Published private(set) var resistanceRange: ResistanceRange?
    @Published private(set) var statusMessage = "Bluetooth en initialisation"
    @Published private(set) var favorites: Set<UUID> = []
    @Published private(set) var favoriteDeviceNames: [UUID: String] = [:]
    @Published private(set) var controlGranted = false
    @Published private(set) var currentResistanceRaw: Int16?

    let logger = BLELogger()
    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var characteristics: [CBUUID: CBCharacteristic] = [:]
    private var controlPoint = FTMSControlPoint()
    private var reconnectTask: Task<Void, Never>?
    private var reconnectIdentifier: UUID?
    private var reconnectAttempt = 0
    private let favoritesKey = "bleFavoritePeripheralUUIDs"
    private let serviceFilter = [FTMSConstants.fitnessMachineService, FTMSConstants.heartRateService]

    override init() {
        super.init()
        let saved = UserDefaults.standard.stringArray(forKey: favoritesKey) ?? []
        favorites = Set(saved.compactMap(UUID.init(uuidString:)))
        let savedNames = UserDefaults.standard.dictionary(forKey: "bleFavoritePeripheralNames") as? [String: String] ?? [:]
        favoriteDeviceNames = Dictionary(uniqueKeysWithValues: savedNames.compactMap { key, value in UUID(uuidString: key).map { ($0, value) } })
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func startScan() {
        guard central.state == .poweredOn else { statusMessage = "Bluetooth non disponible"; return }
        devices.removeAll()
        isScanning = true
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        statusMessage = "Recherche des équipements"
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
    }

    func connect(_ id: UUID) {
        guard let peripheral = peripherals[id], central.state == .poweredOn else { return }
        reconnectTask?.cancel()
        stopScan()
        statusMessage = "Connexion…"
        central.connect(peripheral, options: nil)
    }

    func disconnect() {
        reconnectTask?.cancel()
        reconnectIdentifier = nil
        if let peripheral = connectedPeripheral { central.cancelPeripheralConnection(peripheral) }
    }

    func toggleFavorite(_ id: UUID) {
        if favorites.contains(id) {
            favorites.remove(id)
            favoriteDeviceNames.removeValue(forKey: id)
        } else {
            favorites.insert(id)
            favoriteDeviceNames[id] = devices.first(where: { $0.id == id })?.name ?? "Équipement"
        }
        UserDefaults.standard.set(favorites.map(\.uuidString), forKey: favoritesKey)
        UserDefaults.standard.set(Dictionary(uniqueKeysWithValues: favoriteDeviceNames.map { ($0.key.uuidString, $0.value) }), forKey: "bleFavoritePeripheralNames")
        refreshDeviceFavorite(id)
    }

    func reconnectToFavorite(_ id: UUID) {
        guard favorites.contains(id) else { statusMessage = "Choisissez d'abord un favori"; return }
        reconnectIdentifier = id
        reconnectAttempt = 0
        reconnectTask?.cancel()
        startReconnectLoop(id)
    }

    private func startReconnectLoop(_ id: UUID) {
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled && !isConnected && reconnectIdentifier == id {
                if central.state == .poweredOn {
                    if let existing = peripherals[id] {
                        if existing.state != .connecting && existing.state != .connected { central.connect(existing, options: nil) }
                    } else if let retrieved = central.retrievePeripherals(withIdentifiers: [id]).first {
                        peripherals[id] = retrieved
                        if retrieved.state != .connecting && retrieved.state != .connected { central.connect(retrieved, options: nil) }
                    }
                }
                statusMessage = reconnectAttempt < 3 ? "Reconnexion rapide \(reconnectAttempt + 1)/3" : "Nouvel essai dans 15 s"
                let delay: Duration = reconnectAttempt < 3 ? .seconds(1) : .seconds(15)
                reconnectAttempt += 1
                do { try await Task.sleep(for: delay) }
                catch { return }
            }
        }
    }

    func requestControl() {
        guard isConnected, let characteristic = characteristics[FTMSConstants.fitnessMachineControlPoint] else { return }
        send(controlPoint.requestControl(), to: characteristic, requireControl: false)
    }

    func adjustResistance(direction: Int16) {
        guard isConnected, controlGranted, featureInfo?.supportsTargetResistance == true,
              let characteristic = characteristics[FTMSConstants.fitnessMachineControlPoint] else {
            statusMessage = "Connexion, capacité résistance et contrôle FTMS requis"
            return
        }
        let base = currentResistanceRaw ?? resistanceRange?.minimumRaw ?? 0
        let increment = max(1, Int(resistanceRange?.incrementRaw ?? 1))
        let proposed = Int(base) + (direction < 0 ? -increment : increment)
        let low = Int(resistanceRange?.minimumRaw ?? Int16.min)
        let high = Int(resistanceRange?.maximumRaw ?? Int16.max)
        let bounded = Int16(max(low, min(high, proposed)))
        guard let command = controlPoint.targetResistance(bounded) else { return }
        currentResistanceRaw = bounded
        controlPoint.enqueue(command)
        dispatchQueuedCommand(to: characteristic)
    }

    func sendManualHex(_ text: String) {
        guard isConnected else { statusMessage = "Envoi impossible hors connexion"; return }
        let cleaned = text.replacingOccurrences(of: "[^0-9A-Fa-f]", with: "", options: .regularExpression)
        guard cleaned.count >= 2, cleaned.count.isMultiple(of: 2),
              let characteristic = characteristics.values.first(where: { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) }) else {
            statusMessage = "Hex invalide ou aucune caractéristique inscriptible"
            return
        }
        var bytes: [UInt8] = []
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let end = cleaned.index(index, offsetBy: 2)
            guard let value = UInt8(cleaned[index..<end], radix: 16) else { return }
            bytes.append(value)
            index = end
        }
        send(Data(bytes), to: characteristic, requireControl: false)
    }

    private var connectedPeripheral: CBPeripheral? {
        peripherals.values.first(where: { $0.state == .connected })
    }

    private func dispatchQueuedCommand(to characteristic: CBCharacteristic) {
        guard let next = controlPoint.takeNextQueuedCommand() else { return }
        send(next, to: characteristic, requireControl: true)
    }

    private func send(_ data: Data, to characteristic: CBCharacteristic, requireControl: Bool) {
        guard let peripheral = connectedPeripheral, peripheral.state == .connected else {
            statusMessage = "Commande refusée: aucun appareil connecté"
            return
        }
        if requireControl && !controlGranted {
            statusMessage = "Commande refusée: contrôle FTMS non accordé"
            return
        }
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        guard type == .withResponse || characteristic.properties.contains(.writeWithoutResponse) else {
            statusMessage = "Caractéristique non inscriptible"
            return
        }
        logger.recordTX(data)
        peripheral.writeValue(data, for: characteristic, type: type)
    }

    private func refreshDeviceFavorite(_ id: UUID) {
        guard let index = devices.firstIndex(where: { $0.id == id }) else { return }
        devices[index] = BLEDevice(id: id, name: devices[index].name, rssi: devices[index].rssi, isFavorite: favorites.contains(id))
    }

    private func consume(_ data: Data, characteristic: CBCharacteristic) {
        logger.recordRX(data)
        switch characteristic.uuid {
        case FTMSConstants.rowerData:
            if let parsed = FTMSRowerParser.parse(data) { metrics.rower = parsed }
        case FTMSConstants.heartRateMeasurement:
            if let parsed = HeartRateParser.parse(data) { metrics.heartRate = parsed.beatsPerMinute }
        case FTMSConstants.fitnessMachineFeature:
            featureInfo = FTMSFeatures.parse(data)
        case FTMSConstants.supportedResistanceLevelRange:
            resistanceRange = ResistanceRange.parse(data)
            if currentResistanceRaw == nil { currentResistanceRaw = resistanceRange?.minimumRaw }
        case FTMSConstants.fitnessMachineControlPoint:
            if let response = controlPoint.consumeResponse(data) {
                controlGranted = controlPoint.controlGranted
                statusMessage = response.resultCode == 0x01 ? "Réponse FTMS acceptée" : "Réponse FTMS: code \(response.resultCode)"
                dispatchQueuedCommand(to: characteristic)
            }
        default: break
        }
    }
}

extension BLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            statusMessage = central.state == .poweredOn ? "Bluetooth prêt" : "Bluetooth indisponible (\(central.state.rawValue))"
            if central.state != .poweredOn {
                isScanning = false
            } else if let id = reconnectIdentifier, favorites.contains(id), !isConnected {
                startReconnectLoop(id)
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? "Équipement sans nom"
            let advertised = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
            let hasKnownService = advertised.contains { serviceFilter.contains($0) }
            guard name.localizedCaseInsensitiveHasPrefix("Domyos") || hasKnownService else { return }
            peripherals[peripheral.identifier] = peripheral
            if favorites.contains(peripheral.identifier), favoriteDeviceNames[peripheral.identifier] != name {
                favoriteDeviceNames[peripheral.identifier] = name
                UserDefaults.standard.set(Dictionary(uniqueKeysWithValues: favoriteDeviceNames.map { ($0.key.uuidString, $0.value) }), forKey: "bleFavoritePeripheralNames")
            }
            let device = BLEDevice(id: peripheral.identifier, name: name, rssi: RSSI.intValue, isFavorite: favorites.contains(peripheral.identifier))
            if let idx = devices.firstIndex(where: { $0.id == device.id }) { devices[idx] = device } else { devices.append(device) }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            connectedName = peripheral.name ?? "Équipement"
            isConnected = true
            statusMessage = "Connecté — découverte des services"
            characteristics.removeAll()
            controlPoint = FTMSControlPoint()
            controlGranted = false
            peripheral.delegate = self
            peripheral.discoverServices(serviceFilter)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            isConnected = false
            connectedName = nil
            statusMessage = "Échec connexion: \(error?.localizedDescription ?? "inconnu")"
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            isConnected = false
            connectedName = nil
            controlGranted = false
            currentResistanceRaw = nil
            characteristics.removeAll()
            statusMessage = error.map { "Déconnecté: \($0.localizedDescription)" } ?? "Déconnecté"
        }
    }
}

extension BLEManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil else { return }
        Task { @MainActor in peripheral.services?.forEach { peripheral.discoverCharacteristics(nil, for: $0) } }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            for characteristic in service.characteristics ?? [] {
                characteristics[characteristic.uuid] = characteristic
                if characteristic.uuid == FTMSConstants.rowerData || characteristic.uuid == FTMSConstants.heartRateMeasurement || characteristic.uuid == FTMSConstants.fitnessMachineStatus || characteristic.uuid == FTMSConstants.fitnessMachineControlPoint {
                    peripheral.setNotifyValue(true, for: characteristic)
                }
                if characteristic.uuid == FTMSConstants.fitnessMachineFeature || characteristic.uuid == FTMSConstants.supportedResistanceLevelRange {
                    peripheral.readValue(for: characteristic)
                }
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let value = characteristic.value else { return }
        Task { @MainActor [weak self] in self?.consume(value, characteristic: characteristic) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let error else { return }
        Task { @MainActor [weak self] in self?.statusMessage = "Erreur d'écriture: \(error.localizedDescription)" }
    }
}
