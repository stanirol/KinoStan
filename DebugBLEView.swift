import Charts
import SwiftUI

struct DebugBLEView: View {
    @StateObject private var manager = BLEManager()
    @State private var manualHex = ""
    @State private var powerHistory: [MetricPoint] = []
    @State private var selectedFavorite: UUID?

    var body: some View {
        NavigationStack {
            List {
                Section("État") {
                    LabeledContent("Bluetooth", value: manager.statusMessage)
                    LabeledContent("Connexion", value: manager.connectedName ?? "Aucun appareil")
                    HStack {
                        Button(manager.isScanning ? "Arrêter le scan" : "Scanner", systemImage: manager.isScanning ? "stop.fill" : "antenna.radiowaves.left.and.right") {
                            manager.isScanning ? manager.stopScan() : manager.startScan()
                        }
                        .buttonStyle(.borderedProminent)
                        if manager.isConnected {
                            Button("Déconnecter", systemImage: "xmark.circle") { manager.disconnect() }
                                .buttonStyle(.bordered)
                        }
                    }
                }

                Section("Favoris enregistrés") {
                    if manager.favorites.isEmpty {
                        Text("Aucun favori enregistré")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(manager.favorites).sorted { $0.uuidString < $1.uuidString }, id: \.self) { favoriteID in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(manager.favoriteDeviceNames[favoriteID] ?? "Équipement favori")
                                    Text(favoriteID.uuidString).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Reconnexion rapide") {
                                    selectedFavorite = favoriteID
                                    manager.reconnectToFavorite(favoriteID)
                                }
                            }
                        }
                    }
                }

                Section("Appareils détectés") {
                    if manager.devices.isEmpty {
                        ContentUnavailableView("Aucun appareil", systemImage: "dot.radiowaves.left.and.right", description: Text("Lancez un scan ou vérifiez que l’équipement est disponible."))
                    } else {
                        ForEach(manager.devices) { device in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(device.name).font(.headline)
                                        Text("RSSI \(device.rssi) dBm · \(device.id.uuidString)")
                                            .font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button(device.isFavorite ? "Favori" : "Ajouter favori", systemImage: device.isFavorite ? "star.fill" : "star") {
                                        manager.toggleFavorite(device.id)
                                    }
                                    .labelStyle(.iconOnly)
                                    .accessibilityLabel(device.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris")
                                }
                                HStack {
                                    Button("Connecter") { manager.connect(device.id) }
                                        .buttonStyle(.borderedProminent)
                                    if device.isFavorite {
                                        Button("Reconnexion rapide") {
                                            selectedFavorite = device.id
                                            manager.reconnectToFavorite(device.id)
                                        }
                                        .buttonStyle(.bordered)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section("Mesures en direct") {
                    metric("Cadence", manager.metrics.rower.strokesPerMinute.map { "\($0) SPM" })
                    metric("Coups", manager.metrics.rower.strokeCount.map { String($0) })
                    metric("Allure", manager.metrics.rower.paceSecondsPer500m.map { String(format: "%d:%04.1f / 500 m", Int($0) / 60, $0.truncatingRemainder(dividingBy: 60)) })
                    metric("Puissance", manager.metrics.rower.powerWatts.map { "\($0) W" })
                    metric("Distance", manager.metrics.rower.distanceMeters.map { "\($0) m" })
                    metric("Temps écoulé", manager.metrics.rower.elapsedSeconds.map { "\($0) s" })
                    metric("Fréquence cardiaque", manager.metrics.heartRate.map { "\($0) bpm" })
                    if !powerHistory.isEmpty {
                        Chart(powerHistory) { point in
                            LineMark(x: .value("Temps", point.date), y: .value("Puissance", point.value))
                        }
                        .frame(height: 130)
                        .accessibilityLabel("Historique de puissance en watts")
                    }
                }

                Section("Contrôle FTMS") {
                    Text(manager.featureInfo.map { $0.supportsTargetResistance ? "Résistance cible annoncée" : "Résistance cible non annoncée" } ?? "Fonctionnalités non lues")
                        .font(.subheadline)
                    if let range = manager.resistanceRange {
                        Text("Cible courante: \(manager.currentResistanceRaw.map { String($0) } ?? "—") (unités brutes)")
                            .font(.caption)
                        Text("Plage brute: \(range.minimumRaw)…\(range.maximumRaw), pas \(range.incrementRaw). Hypothèses raw \(range.rawValues.minimum, specifier: "%.0f")…\(range.rawValues.maximum, specifier: "%.0f") / x10 \(range.x10Hypothesis.minimum, specifier: "%.1f")…\(range.x10Hypothesis.maximum, specifier: "%.1f")")
                            .font(.caption)
                    }
                    Button("Demander le contrôle") { manager.requestControl() }
                        .buttonStyle(.borderedProminent)
                    HStack {
                        Button("− Résistance") { manager.adjustResistance(direction: -1) }
                        Button("+ Résistance") { manager.adjustResistance(direction: 1) }
                    }
                    .buttonStyle(.bordered)
                    Text("Un pas par pression; aucune commande avant accord du contrôle.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Envoi manuel hexadécimal") {
                    TextField("Exemple: 01 02 A0", text: $manualHex)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                    Button("Envoyer sur caractéristique inscriptible") { manager.sendManualHex(manualHex) }
                        .disabled(!manager.isConnected)
                }

                Section("Journal TX/RX · \(manager.logger.entries.count)") {
                    Button("Effacer le journal", systemImage: "trash") { manager.logger.clear() }
                    ForEach(manager.logger.entries.reversed()) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(entry.direction) · \(entry.timestamp.formatted(date: .omitted, time: .standard))")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(entry.hex.isEmpty ? "(vide)" : entry.hex)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            .navigationTitle("Debug BLE")
            .onChange(of: manager.metrics.rower.powerWatts) { _, value in
                guard let value else { return }
                powerHistory.append(MetricPoint(date: .now, value: value))
                if powerHistory.count > 30 { powerHistory.removeFirst(powerHistory.count - 30) }
            }
        }
    }

    @ViewBuilder private func metric(_ title: String, _ value: String?) -> some View {
        LabeledContent(title, value: value ?? "—")
    }
}

private struct MetricPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Int
}
