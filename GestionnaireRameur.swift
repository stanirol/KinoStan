import Foundation
import CoreBluetooth
import Combine

@MainActor
final class GestionnaireRameur: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var connecte = false
    @Published private(set) var metriques = Metriques()
    @Published private(set) var plageResistance: ClosedRange<Int>?
    @Published private(set) var plagePuissance: ClosedRange<Int>?
    @Published private(set) var fonctionnalites: Data?
    @Published private(set) var dernierStatut: Data?
    @Published private(set) var journal: [String] = []
    @Published private(set) var etatControle = "Contrôle non autorisé"
    @Published private(set) var echelle = "inconnue"
    @Published private(set) var niveauAffiche: Int?
    @Published private(set) var cibleAffichee: Int?
    @Published private(set) var refusConsecutifs = 0
    @Published private(set) var resistanceManuelle = true

    private var central: CBCentralManager!
    private var peripherique: CBPeripheral?
    private var caracteres: [CBUUID: CBCharacteristic] = [:]
    private var autorisation = false
    private var controleActif = false
    private var reprises = 0
    private var retry: Timer?
    private var pendingOpcode: UInt8?
    private var apresControle: (() -> Void)?
    private var blocCible: Bloc?
    private var niveauCible = 0
    private var niveauCommande: Int?
    private var puissanceCommande: Int?
    private var scaleX10 = false
    private var utiliseOctet = false
    private var echelleDecidee = false
    private var timerRampe: Timer?
    private var timerControle: Timer?
    private var machineKey = ""
    private var premierDemarrage = true
    private var enPause = false
    private var ecartEchelleEssaye = false
    private var notificationDivergente = false
    private var sequenceControlePrete = false
    private var notificationsControlePretes = false

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func scanner() {
        guard central.state == .poweredOn else { etatControle = "Bluetooth indisponible"; return }
        central.scanForPeripherals(withServices: [UUIDFTMS.service])
        etatControle = autorisation ? "Recherche du rameur…" : "Connecter pour lire les données"
    }

    func definirAutorisation(_ autorisee: Bool) {
        autorisation = autorisee
        if !autorisee {
            controleActif = false
            timerRampe?.invalidate()
            etatControle = "Contrôle non autorisé"
        } else {
            etatControle = connecte ? "Autorisé · en attente du démarrage" : "Autorisé · connexion en cours"
        }
    }

    func demarrerControle(pour bloc: Bloc?) {
        guard autorisation else { etatControle = "Contrôle non autorisé"; return }
        controleActif = true
        enPause = false
        resistanceManuelle = false
        blocCible = bloc
        guard connecte else { etatControle = "En attente de reconnexion"; return }
        if sequenceControlePrete {
            envoyer([0x07], opcode: 0x07) { [weak self] in self?.etatControle = "Reprise · résistance conservée" }
        } else { preparerControle() }
    }

    func changerResistance(_ delta: Int) {
        guard autorisation, controleActif, !resistanceManuelle, connecte, let plage = plageResistance else { return }
        niveauCible = min(plage.upperBound, max(plage.lowerBound, niveauCible + delta))
        cibleAffichee = niveauCible
        UserDefaults.standard.set(niveauCible, forKey: "KinoStan.niveau.\(machineKey)")
        if pendingOpcode == nil { envoyerResistance(niveauCible) }
        programmerRampe()
    }

    func changerBloc(_ bloc: Bloc?) {
        blocCible = bloc
        guard autorisation, controleActif, connecte, !resistanceManuelle else { return }
        if let bloc, supportPuissance, let watts = bloc.cibleWatts, let puissance = plagePuissance, puissance.contains(watts) {
            if pendingOpcode == nil { envoyerPuissance(watts) }
        } else {
            niveauCible = cibleFacile(pour: bloc)
            cibleAffichee = niveauCible
            UserDefaults.standard.set(niveauCible, forKey: "KinoStan.niveau.\(machineKey)")
            programmerRampe()
        }
    }

    func mettreEnPause() {
        enPause = true; controleActif = false; timerRampe?.invalidate()
        pendingOpcode = nil; apresControle = nil; refuseCourant = nil; sequenceControlePrete = false
        etatControle = "En pause · résistance conservée"
    }
    func arreterControle() {
        enPause = false; timerRampe?.invalidate(); controleActif = false
        pendingOpcode = nil; apresControle = nil; refuseCourant = nil; sequenceControlePrete = false
        etatControle = "Arrêt · résistance conservée"
    }

    private var supportResistance: Bool {
        guard let d = fonctionnalites, d.count >= 8 else { return false }
        let b = Array(d)
        let cibles = UInt32(b[4]) | UInt32(b[5]) << 8 | UInt32(b[6]) << 16 | UInt32(b[7]) << 24
        return cibles & (1 << 2) != 0
    }
    private var supportPuissance: Bool {
        guard let d = fonctionnalites, d.count >= 8 else { return false }
        let b = Array(d)
        let cibles = UInt32(b[4]) | UInt32(b[5]) << 8 | UInt32(b[6]) << 16 | UInt32(b[7]) << 24
        return cibles & (1 << 3) != 0
    }

    private func preparerControle() {
        guard !sequenceControlePrete, pendingOpcode == nil else { return }
        guard connecte else { etatControle = "Déconnecté · aucune commande envoyée"; return }
        guard caracteres[UUIDFTMS.controle] != nil, notificationsControlePretes else { etatControle = "Activation des indications FTMS…"; return }
        guard let plage = plageResistance, (fonctionnalites?.count ?? 0) >= 8 else { etatControle = "Lecture Feature/plages FTMS…"; return }
        guard supportResistance else { etatControle = "Résistance non prise en charge · mode manuel"; basculerManuel(); return }
        lireEchelle()
        etatControle = "Demande de contrôle…"
        let restaure = UserDefaults.standard.object(forKey: "KinoStan.niveau.\(machineKey)") as? Int
        niveauCible = premierDemarrage ? plage.lowerBound : min(plage.upperBound, max(plage.lowerBound, restaure ?? plage.lowerBound))
        cibleAffichee = niveauCible
        etatControle = "Demande de contrôle…"
        sequenceControlePrete = true
        envoyer([0x00], opcode: 0x00) { [weak self] in
            guard let self else { return }
            self.envoyer([0x07], opcode: 0x07) { [weak self] in
                guard let self else { return }
                // Démarrer toujours sur le niveau facile restauré/minimum, pas sur un bloc intense.
                self.envoyerResistance(self.niveauCible)
                self.premierDemarrage = false

                self.timerControle?.invalidate()
            }
        }
    }

    private func cibleFacile(pour bloc: Bloc?) -> Int {
        guard let plage = plageResistance else { return 0 }
        let step = max(1, (plage.upperBound - plage.lowerBound) / 10)
        let base = plage.lowerBound
        let inc = (bloc?.type == .effort) ? step * 3 : (bloc?.type == .recup ? step : 0)
        return min(plage.upperBound, base + inc)
    }

    private func lireEchelle() {
        guard let plage = plageResistance else { return }
        let saved = UserDefaults.standard.string(forKey: "KinoStan.echelle.\(machineKey)")
        if let saved {
            scaleX10 = saved.contains("x10")
            utiliseOctet = saved.contains("octet") && !scaleX10
            echelleDecidee = true
        } else {
            utiliseOctet = plage.upperBound == 15 || plage.upperBound == 32
            scaleX10 = false
            echelleDecidee = false
        }
        majEchelle()
    }

    private func majEchelle() { echelle = scaleX10 ? "x10 · sint16" : (utiliseOctet ? "brute · uint8" : "brute · sint16") }
    private func enregistrerEchelle() {
        UserDefaults.standard.set((scaleX10 ? "sint16x10" : (utiliseOctet ? "octetbrute" : "sint16brute")), forKey: "KinoStan.echelle.\(machineKey)")
        echelleDecidee = true
        majEchelle()
    }

    private func programmerRampe() {
        timerRampe?.invalidate()
        guard connecte, autorisation, controleActif, !resistanceManuelle else { return }
        timerRampe = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            guard self.connecte, self.autorisation, self.controleActif else { t.invalidate(); return }
            guard self.pendingOpcode == nil else { return }
            if self.niveauCible == self.niveauAffiche { t.invalidate(); return }
            let next = self.niveauCible > (self.niveauAffiche ?? self.niveauCible) ? (self.niveauAffiche ?? self.niveauCible) + 1 : (self.niveauAffiche ?? self.niveauCible) - 1
            self.envoyerResistance(next)
        }
    }

    private func envoyerResistance(_ niveau: Int) {
        guard connecte, autorisation, controleActif, !enPause, !resistanceManuelle, pendingOpcode == nil,
              let plage = plageResistance, plage.contains(niveau), supportResistance else { return }
        let valeur = niveau * (scaleX10 ? 10 : 1)
        var bytes: [UInt8] = [0x04]
        if utiliseOctet && !scaleX10 { bytes.append(UInt8(clamping: valeur)) }
        else { bytes += [UInt8(truncatingIfNeeded: valeur), UInt8(truncatingIfNeeded: valeur >> 8)] }
        niveauCommande = niveau
        log("→ Résistance \(niveau), octets \(hex(bytes))")
        envoyer(bytes, opcode: 0x04) { [weak self] in
            guard let self else { return }
            self.niveauAffiche = niveau
            self.refusConsecutifs = 0
            self.etatControle = "Contrôle actif · résistance \(niveau)"
            UserDefaults.standard.set(niveau, forKey: "KinoStan.niveau.\(self.machineKey)")
            if !self.echelleDecidee { self.enregistrerEchelle() }
            if niveau != self.niveauCible { self.programmerRampe() }
            else if let bloc = self.blocCible, self.supportPuissance, let watts = bloc.cibleWatts,
                    let range = self.plagePuissance, range.contains(watts), self.puissanceCommande != watts {
                self.envoyerPuissance(watts)
            }
        } refuse: { }
    }

    private func envoyerPuissance(_ watts: Int) {
        guard connecte, autorisation, controleActif, !enPause, supportPuissance, let range = plagePuissance, range.contains(watts), pendingOpcode == nil else { return }
        let v = Int16(clamping: watts)
        let bytes: [UInt8] = [0x05, UInt8(truncatingIfNeeded: v), UInt8(truncatingIfNeeded: v >> 8)]
        puissanceCommande = watts
        log("→ Puissance cible \(watts) W, octets \(hex(bytes))")
        envoyer(bytes, opcode: 0x05) { [weak self] in self?.etatControle = "Contrôle actif · cible \(watts) W" } refuse: { [weak self] in
            self?.puissanceCommande = nil
            self?.log("Cible watts refusée · repli résistance")
            if let bloc = self?.blocCible { self?.niveauCible = self?.cibleFacile(pour: bloc) ?? 0; self?.envoyerResistance(self?.niveauCible ?? 0) }
        }
    }

    private func envoyer(_ bytes: [UInt8], opcode: UInt8, succes: (() -> Void)? = nil, refuse: (() -> Void)? = nil) {
        guard connecte, autorisation, controleActif, !enPause, let p = peripherique, let c = caracteres[UUIDFTMS.controle] else { log("Commande bloquée : non connecté/non autorisé/en pause"); return }
        guard pendingOpcode == nil else { return }
        pendingOpcode = opcode
        apresControle = succes
        refuseCourant = refuse
        log("→ CP \(hex(bytes))")
        p.writeValue(Data(bytes), for: c, type: .withResponse)
    }
    private var refuseCourant: (() -> Void)?

    private func traiterIndication(_ data: Data) {
        let b = Array(data)
        log("← CP \(hex(b))")
        guard b.count >= 3, b[0] == 0x80, let opcode = pendingOpcode, b[1] == opcode else { return }
        pendingOpcode = nil
        let result = b[2]
        let success = result == 0x01
        let continuation = apresControle
        apresControle = nil
        let refusal = refuseCourant
        refuseCourant = nil
        if success {
            refusConsecutifs = 0
            continuation?()
            if opcode == 0x04, notificationDivergente, !scaleX10, (plageResistance?.upperBound == 15 || plageResistance?.upperBound == 32) {
                notificationDivergente = false
                scaleX10 = true; enregistrerEchelle(); log("Valeur notifiée différente · nouvel essai x10")
                if let niveau = niveauCommande { envoyerResistance(niveau) }
            }
        } else {
            refusConsecutifs += 1
            log("Refus FTMS résultat 0x\(String(result, radix: 16)) · \(refusConsecutifs)/5")
            if opcode == 0x00 || opcode == 0x07 { sequenceControlePrete = false; basculerManuel() }
            else if opcode == 0x04, !scaleX10, (plageResistance?.upperBound == 15 || plageResistance?.upperBound == 32) {
                refusConsecutifs = 0
                scaleX10 = true; enregistrerEchelle(); log("Refus raw · nouvel essai x10")
                if let niveau = niveauCommande { envoyerResistance(niveau) }
            } else if refusConsecutifs >= 5 { basculerManuel() }
            else { refusal?() }
        }
    }

    private func basculerManuel() { resistanceManuelle = true; timerRampe?.invalidate(); etatControle = "Résistance manuelle · commandes suspendues"; log("Bascule en résistance manuelle") }
    private func log(_ texte: String) { journal.insert("\(Date().formatted(date: .omitted, time: .standard))  \(texte)", at: 0); if journal.count > 30 { journal.removeLast(journal.count - 30) } }
    private func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02X", $0) }.joined(separator: " ") }

    func centralManagerDidUpdateState(_ central: CBCentralManager) { if central.state == .poweredOn, peripherique == nil { scanner() } }
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        guard peripherique == nil else { return }
        peripherique = peripheral; machineKey = peripheral.identifier.uuidString
        central.stopScan(); peripheral.delegate = self; central.connect(peripheral, options: nil)
    }
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connecte = true; reprises = 0; retry?.invalidate(); retry = nil
        caracteres.removeAll(); notificationsControlePretes = false; fonctionnalites = nil; plageResistance = nil; plagePuissance = nil; peripheral.discoverServices([UUIDFTMS.service]); etatControle = "Connecté · lecture FTMS"
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) { connecte = false; log("Échec connexion : \(error?.localizedDescription ?? "inconnu")"); reconnecter() }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connecte = false; pendingOpcode = nil; sequenceControlePrete = false; timerRampe?.invalidate(); etatControle = "Déconnecté · niveau conservé, aucun ordre envoyé"; log("Déconnexion · résistance conservée")
        reconnecter()
    }
    private func reconnecter() {
        guard let p = peripherique else { return }
        if reprises < 3 { reprises += 1; log("Reconnexion immédiate \(reprises)/3"); central.connect(p, options: nil) }
        else {
            retry?.invalidate(); retry = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
                guard let self, let p = self.peripherique, !self.connecte else { return }
                self.log("Nouvelle tentative de reconnexion (15 s)"); self.central.connect(p, options: nil)
            }
        }
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] { peripheral.discoverCharacteristics([UUIDFTMS.feature, UUIDFTMS.rameur, UUIDFTMS.controle, UUIDFTMS.statut, UUIDFTMS.plageResistance, UUIDFTMS.plagePuissance], for: service) }
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for characteristic in service.characteristics ?? [] {
            caracteres[characteristic.uuid] = characteristic
            if characteristic.uuid == UUIDFTMS.rameur || characteristic.uuid == UUIDFTMS.statut { peripheral.setNotifyValue(true, for: characteristic) }
            if characteristic.uuid == UUIDFTMS.controle { peripheral.setNotifyValue(true, for: characteristic) }
            if [UUIDFTMS.feature, UUIDFTMS.plageResistance, UUIDFTMS.plagePuissance].contains(characteristic.uuid) { peripheral.readValue(for: characteristic) }
        }
        if controleActif, autorisation, connecte, !sequenceControlePrete,
           plageResistance != nil, fonctionnalites != nil, caracteres[UUIDFTMS.controle] != nil { preparerControle() }
    }
    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == UUIDFTMS.controle else { return }
        notificationsControlePretes = error == nil && characteristic.isNotifying
        log(notificationsControlePretes ? "Indications 2AD9 actives" : "Indications 2AD9 indisponibles")
        if notificationsControlePretes, controleActif, autorisation { preparerControle() }
    }
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            log("Erreur écriture : \(error.localizedDescription)")
            let failed = pendingOpcode
            pendingOpcode = nil
            refuseConsecutifs += 1
            refuseCourant?(); refuseCourant = nil; apresControle = nil
            if failed == 0x00 || failed == 0x07 { sequenceControlePrete = false; basculerManuel() }
            else if refusConsecutifs >= 5 { basculerManuel() }
            return
        }
    }
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        switch characteristic.uuid {
        case UUIDFTMS.rameur:
            if let m = lireRameur(data) {
                metriques = m
                if let observed = m.resistance, let commanded = niveauCommande, abs(observed - commanded) > 1,
                   !ecartEchelleEssaye, !scaleX10, (plageResistance?.upperBound == 15 || plageResistance?.upperBound == 32) {
                    ecartEchelleEssaye = true; notificationDivergente = true; log("Écart valeur notifiée · essai échelle x10 après réponse CP")
                    if pendingOpcode == nil { notificationDivergente = false; scaleX10 = true; enregistrerEchelle(); envoyerResistance(commanded) }
                }
            }
        case UUIDFTMS.feature: fonctionnalites = data; log("Feature 2ACC : \(hex(Array(data)))")
        case UUIDFTMS.statut: dernierStatut = data; log("Statut 2ADA : \(hex(Array(data)))")
        case UUIDFTMS.plageResistance: plageResistance = lirePlage(data); log("Plage résistance 2AD6 : \(hex(Array(data))) → \(plageResistance.map { "\($0.lowerBound)…\($0.upperBound)" } ?? "invalide")"); lireEchelle(); if controleActif && autorisation && pendingOpcode == nil { preparerControle() }
        case UUIDFTMS.plagePuissance: plagePuissance = lirePlage(data); log("Plage puissance 2AD8 : \(hex(Array(data))) → \(plagePuissance.map { "\($0.lowerBound)…\($0.upperBound)" } ?? "invalide")")
        case UUIDFTMS.controle: traiterIndication(data)
        default: break
        }
        if controleActif, autorisation, connecte, !enPause, !resistanceManuelle, pendingOpcode == nil, !sequenceControlePrete,
           plageResistance != nil, fonctionnalites != nil, caracteres[UUIDFTMS.controle] != nil { preparerControle() }
    }
}
