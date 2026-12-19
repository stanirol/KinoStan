import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            DebugBLEView()
                .tabItem { Label("Debug BLE", systemImage: "antenna.radiowaves.left.and.right") }
            SettingsView()
                .tabItem { Label("Réglages", systemImage: "gearshape") }
        }
    }
}

private struct SettingsView: View {
    @AppStorage("sessionActive") private var sessionActive = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Application") {
                    LabeledContent("Nom", value: "Domyos Coach")
                    LabeledContent("Version", value: "Étape 1 · iOS 17")
                    LabeledContent("Plateformes", value: "iPhone et iPad")
                }
                Section("Séance") {
                    Toggle("Session active — garder l’écran éveillé", isOn: $sessionActive)
                }
                Section("À propos") {
                    Text("Base native SwiftUI, CoreBluetooth, SwiftData et Swift Charts. L’onglet Debug BLE permet les essais matériels.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Réglages")
        }
    }
}
