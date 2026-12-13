import SwiftUI
import Combine
import UIKit

struct AccueilView: View {
 @EnvironmentObject var stockage: Stockage
 @State private var sport: Sport = .rameur
 var body: some View {
  NavigationStack {
   List {
    Section { Picker("Sport", selection: $sport) { ForEach(Sport.allCases) { Text($0.libelle).tag($0) } }.pickerStyle(.segmented) }
    Section("Séances disponibles") {
     ForEach(stockage.seances.filter { $0.sport == sport }) { s in
      NavigationLink(destination: AvantDepartView(seance: s)) { VStack(alignment: .leading) { Text(s.nom).font(.headline); Text("\(s.type.libelle) · \(formatMMSS(s.dureeTotale))").font(.caption) } }
     }.onDelete { offsets in let values = stockage.seances.filter { $0.sport == sport }; for i in offsets { stockage.supprimer(values[i]) } }
    }
    Section { NavigationLink("Créer une séance", destination: CreateurSeance().environmentObject(stockage)); NavigationLink("Historique", destination: HistoriqueView().environmentObject(stockage)) }
    Section("Bibliothèque initiale") { ForEach(Bibliotheque.depart().filter { $0.sport == sport }) { s in NavigationLink(destination: AvantDepartView(seance: s)) { Text("\(s.nom) · \(formatMMSS(s.dureeTotale))") } } }
   }.navigationTitle("Entraînement indoor")
  }
 }
}
struct AvantDepartView: View {
 let seance: Seance
 var body: some View { List { Section("Programme · \(formatMMSS(seance.dureeTotale))") { ForEach(Array(seance.blocsDeplies.enumerated()), id: \.offset) { i, b in HStack { Text("\(i+1)"); Text(b.nom); Spacer(); Text(formatMMSS(b.dureeSecondes)) } } }; Section { NavigationLink("Démarrer en mode manuel", destination: EcranSeance(seance: seance)) } }.navigationTitle(seance.nom) }
}
struct EcranSeance: View {
 let seance: Seance
 @StateObject private var minuteur: Minuteur
 @StateObject private var rameur = GestionnaireRameur()
 @State private var showResume = false
 @State private var secondeUI = Date()
 @Environment(\.scenePhase) private var phase
 init(seance: Seance) { self.seance = seance; _minuteur = StateObject(wrappedValue: Minuteur(seance: seance)) }
 var body: some View {
  VStack(spacing: 18) {
   Text(formatMMSS(minuteur.restant)).font(.system(size: 68, weight: .bold, design: .rounded))
   Text("Restant : \(formatMMSS(minuteur.totalRestant))").font(.headline)
   Text(minuteur.blocCourant?.nom ?? "Séance terminée").font(.title)
   Text("Ensuite : \(minuteur.blocSuivant?.nom ?? "—")")
   Text(rameur.connecte ? "Rameur connecté" : "Mode manuel · recherche Bluetooth").font(.caption)
   if seance.sport == .rameur { ligne("Coups/min", rameur.metriques.coupsParMinute, minuteur.blocCourant?.cibleCoupsParMinute, 2); ligne("Allure / 500 m (s)", rameur.metriques.allure500, minuteur.blocCourant?.cibleAllure500, 5) }
   if let d = minuteur.distanceTotale { Text("Distance : \(d) m") }
   Spacer()
   HStack { Button(minuteur.enPause ? "Reprendre" : "Pause") { minuteur.enPause ? minuteur.reprendre() : minuteur.pause() }; Button("Bloc suivant") { minuteur.suivant() }; Button("Terminer") { minuteur.terminer(); showResume = true } }.buttonStyle(.borderedProminent)
  }.padding().navigationTitle(seance.nom).navigationDestination(isPresented: $showResume) { ResumeView(seance: seance, minuteur: minuteur) }
   .onAppear { UIApplication.shared.isIdleTimerDisabled = true; rameur.scanner(); minuteur.surChangementDeBloc = { Alertes.signaler() } }
   .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
   .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in secondeUI = Date(); minuteur.maj(distance: rameur.metriques.distance); if minuteur.termine { showResume = true } }
   .onChange(of: phase) { v in if v == .active { minuteur.maj(distance: rameur.metriques.distance) } }
 }
 private func ligne(_ titre: String, _ valeur: Int?, _ cible: Int?, _ tolerance: Int) -> some View { HStack { Text(titre); Spacer(); Text(valeur.map { String($0) } ?? "—").foregroundColor(juger(valeur, cible: cible, tolerance: tolerance).couleur); if let c = cible { Text("Cible \(c)").font(.caption) } } }
}
struct ResumeView: View {
 @EnvironmentObject var stockage: Stockage; let seance: Seance; @ObservedObject var minuteur: Minuteur; @State private var rpe = 5; @State private var saved = false
 var body: some View { Form { Text("Durée : \(formatMMSS(minuteur.dureeEcoulee()))"); Text("Distance : \(minuteur.distanceTotale.map { String($0) + " m" } ?? "—")"); Stepper("Effort perçu (RPE) : \(rpe)", value: $rpe, in: 1...10); Button("Enregistrer dans l’historique") { stockage.ajouter(Enregistrement(sport: seance.sport, dureeSecondes: minuteur.dureeEcoulee(), distanceMetres: minuteur.distanceTotale, rpe: rpe, sessionId: seance.id, nom: seance.nom, type: seance.type, terminee: minuteur.dureeEcoulee() >= seance.dureeTotale, controleAccepte: false)); saved = true }.disabled(saved); if saved { Text("Séance enregistrée.") } }.navigationTitle("Résumé") }
}
struct HistoriqueView: View {
 @EnvironmentObject var stockage: Stockage
 var body: some View { List { ForEach(stockage.historique) { e in VStack(alignment: .leading, spacing: 4) { Text(e.nom).font(.headline); Text("\(e.date.formatted(date: .abbreviated, time: .shortened)) · \(e.sport.libelle) · \(formatMMSS(e.dureeSecondes))"); Text("Distance : \(e.distanceMetres.map { String($0) + " m" } ?? "—") · RPE \(e.rpe.map { String($0) } ?? "—") · \(e.terminee ? "Terminée" : "Interrompue")"); if let url = try? e.exporter() { ShareLink(item: url) { Text("Exporter en JSON") } } }.padding(.vertical, 4) } }.navigationTitle("Historique") }
}
