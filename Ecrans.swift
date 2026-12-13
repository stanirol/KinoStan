import SwiftUI
import Combine
import UIKit

struct AccueilView: View {
 @EnvironmentObject var stockage: Stockage
 @AppStorage("kinostan.darkMode") private var darkMode = false
 @State private var sport: Sport = .rameur
 private var seances: [Seance] { stockage.seances.filter { $0.sport == sport } }
 var body: some View {
  NavigationStack {
   ScrollView {
    VStack(alignment: .leading, spacing: 22) {
     HStack(spacing: 12) {
      ZStack { RoundedRectangle(cornerRadius: 16).fill(KSTheme.navy).frame(width: 54, height: 54); Image(systemName: "waveform.path").font(.system(size: 25, weight: .semibold)).foregroundStyle(.white) }
      VStack(alignment: .leading, spacing: 1) { Text("KinoStan").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(KSTheme.navy); Text("Votre rythme, votre séance").font(.subheadline).foregroundStyle(KSTheme.muted) }
      Spacer()
      NavigationLink { ReglagesView() } label: { Image(systemName: "gearshape.fill").font(.title3).foregroundStyle(KSTheme.navy).frame(width: 46, height: 46).background(.white, in: Circle()).overlay(Circle().stroke(KSTheme.border)) }.accessibilityLabel("Réglages")
     }.padding(.top, 8)
     VStack(alignment: .leading, spacing: 12) {
      Text("CHOISIR SON SPORT").font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(KSTheme.muted)
      HStack(spacing: 12) { sportCard(.rameur, icon: "figure.rower"); sportCard(.velo, icon: "figure.indoor.cycle") }
     }
     VStack(alignment: .leading, spacing: 10) {
      Text("Accès rapide").font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(KSTheme.navy)
      LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
       quickAction("Continuer", icon: "play.fill", type: .continue)
       quickAction("HIIT", icon: "bolt.heart.fill", type: .hiit)
       quickAction("Libre", icon: "infinity", type: .libre)
       NavigationLink { CreateurSeance().environmentObject(stockage) } label: { Label("Créer un HIIT", systemImage: "slider.horizontal.3").font(.subheadline.weight(.bold)).frame(maxWidth: .infinity, alignment: .leading).padding(14).foregroundStyle(.black).background(KSTheme.accent, in: RoundedRectangle(cornerRadius: 16)) }
      }.buttonStyle(.plain)
      NavigationLink { HistoriqueView() } label: { Label("Historique des séances", systemImage: "clock.arrow.circlepath").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading).padding(14).foregroundStyle(KSTheme.navy).ksCard() }.buttonStyle(.plain)
     }
     HStack { Text("Séances").font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(KSTheme.navy); Spacer(); Text("\(seances.count) programmes").font(.caption).foregroundStyle(KSTheme.muted) }
     if seances.isEmpty { Text("Aucune séance enregistrée pour ce sport.").font(.subheadline).foregroundStyle(KSTheme.muted).ksCard() }
     ForEach(seances) { s in NavigationLink { AvantDepartView(seance: s) } label: { sessionCard(s) }.buttonStyle(.plain).contextMenu { Button("Supprimer", role: .destructive) { stockage.supprimer(s) } } }
     VStack(alignment: .leading, spacing: 12) {
      Text("Démarrage rapide").font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(KSTheme.navy)
      ForEach(Bibliotheque.depart().filter { $0.sport == sport }) { s in NavigationLink { AvantDepartView(seance: s) } label: { HStack { Image(systemName: s.type == .hiit ? "bolt.heart.fill" : "figure.mixed.cardio").foregroundStyle(KSTheme.accent).frame(width: 40); VStack(alignment: .leading) { Text(s.nom).font(.headline).foregroundStyle(KSTheme.ink); Text("\(s.type.libelle) · \(formatMMSS(s.dureeTotale))").font(.caption).foregroundStyle(KSTheme.muted) }; Spacer(); Image(systemName: "arrow.up.right").foregroundStyle(KSTheme.muted) }.ksCard() }.buttonStyle(.plain) }
     }
    }.padding(20)
   }.background(KSTheme.canvas.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)
  }.preferredColorScheme(darkMode ? .dark : .light)
 }
 private func sportCard(_ value: Sport, icon: String) -> some View {
  Button { sport = value } label: { VStack(alignment: .leading, spacing: 12) { Image(systemName: icon).font(.system(size: 28, weight: .medium)); Text(value.libelle).font(.system(.title3, design: .rounded, weight: .bold)); Text(value == .rameur ? "Puissance & cadence" : "Cadence & résistance").font(.caption) }.foregroundStyle(sport == value ? .white : KSTheme.navy).frame(maxWidth: .infinity, alignment: .leading).padding(16).background(sport == value ? KSTheme.navy : .white, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(sport == value ? KSTheme.navy : KSTheme.border, lineWidth: 1)) }.buttonStyle(.plain)
 }
 private func quickAction(_ title: String, icon: String, type: TypeSeance) -> some View {
  let candidate = seances.first(where: { $0.type == type }) ?? Bibliotheque.depart().first(where: { $0.sport == sport && $0.type == type })
  return Group {
   if let candidate { NavigationLink { AvantDepartView(seance: candidate) } label: { Label(title, systemImage: icon).font(.subheadline.weight(.bold)).frame(maxWidth: .infinity, alignment: .leading).padding(14).foregroundStyle(KSTheme.navy).ksCard() } }
   else { Label(title, systemImage: icon).font(.subheadline.weight(.bold)).frame(maxWidth: .infinity, alignment: .leading).padding(14).foregroundStyle(KSTheme.muted).ksCard() }
  }
 }
 private func sessionCard(_ s: Seance) -> some View { HStack(spacing: 14) { ZStack { RoundedRectangle(cornerRadius: 14).fill(KSTheme.accent.opacity(0.12)).frame(width: 48, height: 48); Image(systemName: s.type == .hiit ? "bolt.fill" : "timer").foregroundStyle(KSTheme.accent) }; VStack(alignment: .leading, spacing: 4) { Text(s.nom).font(.headline).foregroundStyle(KSTheme.ink); Text("\(s.type.libelle) · \(s.blocsDeplies.count) blocs").font(.caption).foregroundStyle(KSTheme.muted) }; Spacer(); Text(formatMMSS(s.dureeTotale)).font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit()).foregroundStyle(KSTheme.navy); Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(KSTheme.muted) }.ksCard() }
}

struct ReglagesView: View {
 @AppStorage("kinostan.darkMode") private var darkMode = false
 var body: some View { Form { Section("Affichage") { Toggle("Mode sombre", isOn: $darkMode); Text("Le mode clair reste le choix par défaut pour une lecture confortable en plein jour.").font(.footnote).foregroundStyle(.secondary) }; Section("À propos") { LabeledContent("Application", value: "KinoStan"); LabeledContent("Compatibilité", value: "iOS 16 · iPhone et iPad"); Text("Lecture Bluetooth FTMS. Le contrôle de résistance reste désactivé tant que vous ne l’autorisez pas avant la séance.").font(.footnote).foregroundStyle(.secondary) } }.navigationTitle("Réglages") }
}

struct AvantDepartView: View {
 @EnvironmentObject private var stockage: Stockage
 let seance: Seance
 @State private var confirmerHIIT = false
 @State private var demarrer = false
 @State private var autoriserControle = false
 var body: some View {
  ScrollView { VStack(alignment: .leading, spacing: 18) {
   VStack(alignment: .leading, spacing: 8) { Text(seance.sport.libelle.uppercased()).font(.caption.weight(.bold)).tracking(1).foregroundStyle(KSTheme.accent); Text(seance.nom).font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(KSTheme.navy); Text("\(seance.type.libelle) · \(formatMMSS(seance.dureeTotale)) · \(seance.blocsDeplies.count) blocs").foregroundStyle(KSTheme.muted) }.frame(maxWidth: .infinity, alignment: .leading).ksCard()
   VStack(alignment: .leading, spacing: 12) { Text("Programme").font(.title3.bold()).foregroundStyle(KSTheme.navy); ForEach(Array(seance.blocsDeplies.enumerated()), id: \.offset) { i,b in HStack(spacing: 10) { Text(String(format: "%02d",i+1)).font(.caption.monospacedDigit().bold()).foregroundStyle(KSTheme.muted).frame(width: 28); RoundedRectangle(cornerRadius: 2).fill(KSTheme.block(b.type)).frame(width: 4,height: 30); VStack(alignment: .leading) { Text(b.nom).font(.subheadline.weight(.semibold)); Text(b.type.libelle).font(.caption).foregroundStyle(KSTheme.muted) }; Spacer(); Text(formatMMSS(b.dureeSecondes)).font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit()) } } }.ksCard()
   if seance.sport == .rameur { VStack(alignment: .leading, spacing: 8) { Toggle("Autoriser le contrôle", isOn: $autoriserControle).tint(KSTheme.accent); Text("Optionnel : autorise l’envoi des commandes FTMS de résistance au Domyos-ROW-1120. Sans coche, KinoStan ne commande jamais le rameur.").font(.footnote).foregroundStyle(KSTheme.muted) }.ksCard() }
   Button { if seance.type == .hiit && stockage.hiitSurSeptJours() >= 2 { confirmerHIIT = true } else { demarrer = true } } label: { Label(autoriserControle ? "Démarrer la séance" : "Démarrer en mode manuel", systemImage: "play.fill").font(.headline).frame(maxWidth: .infinity).padding(17).foregroundStyle(.black).background(KSTheme.accent, in: RoundedRectangle(cornerRadius: 18)) }.buttonStyle(.plain)
  }.padding(20) }.background(KSTheme.canvas.ignoresSafeArea()).navigationDestination(isPresented: $demarrer) { EcranSeance(seance: seance, controleAutorise: autoriserControle) }.navigationTitle("Avant la séance").navigationBarTitleDisplayMode(.inline).alert("Séances HIIT récentes", isPresented: $confirmerHIIT) { Button("Annuler", role: .cancel) {}; Button("Continuer", role: .destructive) { demarrer = true } } message: { Text("Vous avez déjà effectué \(stockage.hiitSurSeptJours()) séances HIIT durant les sept derniers jours. Voulez-vous démarrer cette séance ?") }
 }
}

struct EcranSeance: View {
 let seance: Seance
 let controleAutorise: Bool
 @StateObject private var minuteur: Minuteur
 @StateObject private var rameur = GestionnaireRameur()
 @State private var showResume = false
 @State private var secondeUI = Date()
 @State private var niveauManuel = 0
 @Environment(\.scenePhase) private var phase
 init(seance: Seance, controleAutorise: Bool = false) { self.seance = seance; self.controleAutorise = controleAutorise; _minuteur = StateObject(wrappedValue: Minuteur(seance: seance)) }
 private var bloc: Bloc? { minuteur.blocCourant }
 private var progress: Double { guard let b=bloc,b.dureeSecondes>0 else{return 0}; return min(1,max(0,1-Double(minuteur.restant)/Double(b.dureeSecondes))) }
 var body: some View {
  ScrollView {
   VStack(spacing: 16) {
    VStack(spacing: 4) { Text("TEMPS DU BLOC").font(.caption.weight(.bold)).tracking(1.8).foregroundStyle(KSTheme.accent); Text(formatMMSS(minuteur.restant)).font(.system(size: 76, weight: .bold, design: .rounded).monospacedDigit()).minimumScaleFactor(0.7).foregroundStyle(KSTheme.accent); HStack(spacing: 7) { Text("TOTAL RESTANT").font(.caption2.weight(.bold)).tracking(1); Text(formatMMSS(minuteur.totalRestant)).font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit()) }.foregroundStyle(KSTheme.accent) }.frame(maxWidth: .infinity).padding(.vertical, 22).background(KSTheme.navy, in: RoundedRectangle(cornerRadius: 24))
    HStack(alignment: .top) { VStack(alignment: .leading, spacing: 7) { Text(bloc?.nom ?? "Séance terminée").font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(KSTheme.navy); Text("Ensuite · \(minuteur.blocSuivant?.nom ?? "Fin de séance")").font(.subheadline).foregroundStyle(KSTheme.muted) }; Spacer(); if let b=bloc { Text(b.type.libelle.uppercased()).font(.caption2.weight(.heavy)).tracking(0.6).foregroundStyle(.black).padding(.horizontal,11).padding(.vertical,8).background(KSTheme.block(b.type),in:Capsule()) } }.ksCard()
    VStack(alignment: .leading, spacing: 8) { HStack { Text("Progression du bloc").font(.caption.weight(.semibold)); Spacer(); Text("\(Int(progress*100)) %").font(.caption.monospacedDigit().bold()) }.foregroundStyle(KSTheme.muted); ProgressView(value: progress).tint(bloc.map{KSTheme.block($0.type)} ?? KSTheme.accent) }.ksCard()
    LazyVGrid(columns: [GridItem(.flexible()),GridItem(.flexible()),GridItem(.flexible())], spacing: 10) {
     metric("Puissance", value: rameur.metriques.puissance.map { "\($0)" } ?? "—", unit: "W", target: nil, tolerance: 0)
     metric(seance.sport == .rameur ? "Coups/min" : "Cadence", value: (seance.sport == .rameur ? rameur.metriques.coupsParMinute : rameur.metriques.cadence).map(String.init) ?? "—", unit: seance.sport == .rameur ? "spm" : "rpm", target: seance.sport == .rameur ? bloc?.cibleCoupsParMinute : bloc?.cibleCadence, tolerance: 2)
     if seance.sport == .rameur { metric("Allure / 500 m", value: rameur.metriques.allure500.map(formatMMSS) ?? "—", unit: "min:s", target: bloc?.cibleAllure500, tolerance: 5, actual: rameur.metriques.allure500) }
     metric("Distance", value: minuteur.distanceTotale.map { String(format:"%.2f",Double($0)/1000) } ?? "—", unit: "km", target: nil, tolerance: 0)
     metric("Fréquence cardiaque", value: "—", unit: "bpm", target: nil, tolerance: 0)
     metric("Niveau", value: rameur.niveauAffiche.map(String.init) ?? rameur.metriques.resistance.map(String.init) ?? (niveauManuel == 0 ? "—" : "\(niveauManuel)"), unit: rameur.niveauAffiche == nil && rameur.metriques.resistance == nil ? "manuel" : "résist.", target: nil, tolerance: 0)
    }
    VStack(alignment: .leading, spacing: 10) { HStack { Text("PARCOURS DE SÉANCE").font(.caption.weight(.bold)).tracking(1); Spacer(); Text("\(minuteur.index + (minuteur.termine ? 0 : 1))/\(seance.blocsDeplies.count)").font(.caption.monospacedDigit()) }.foregroundStyle(KSTheme.muted); ScrollView(.horizontal,showsIndicators:false) { HStack(spacing:5) { ForEach(Array(seance.blocsDeplies.enumerated()),id:\.offset) { i,b in VStack(spacing:3) { Circle().fill(KSTheme.navy).frame(width:6,height:6).opacity(i == minuteur.index ? 1 : 0); Capsule().fill(KSTheme.block(b.type).opacity(i == minuteur.index ? 1 : i < minuteur.index ? 0.78 : 0.28)).frame(width:max(18,min(80,CGFloat(b.dureeSecondes)/CGFloat(max(1,seance.dureeTotale))*350)),height:10).overlay(Capsule().stroke(i == minuteur.index ? KSTheme.navy : .clear,lineWidth:2)) } } } } }.ksCard()
    HStack(spacing: 12) { Button { niveauManuel=max(0,niveauManuel-1); rameur.changerResistance(-1) } label: { Image(systemName:"minus").font(.title2.bold()).frame(maxWidth:.infinity).frame(height:58).background(KSTheme.surface,in:RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).stroke(KSTheme.border)) }; Button { niveauManuel=min(20,niveauManuel+1); rameur.changerResistance(1) } label: { Image(systemName:"plus").font(.title2.bold()).frame(maxWidth:.infinity).frame(height:58).background(KSTheme.accent,in:RoundedRectangle(cornerRadius:16)).foregroundStyle(.black) } }.buttonStyle(.plain).foregroundStyle(KSTheme.navy)
    if rameur.resistanceManuelle || !controleAutorise || !rameur.connecte || minuteur.enPause || minuteur.termine { HStack(spacing: 9) { Image(systemName:"hand.raised.fill"); Text("RÉSISTANCE MANUELLE · \(rameur.etatControle)").font(.caption.weight(.semibold)); Spacer(minLength:0) }.foregroundStyle(.black).padding(13).frame(maxWidth:.infinity,alignment:.leading).background(KSTheme.accent.opacity(0.28),in:RoundedRectangle(cornerRadius:14)) } else { HStack { Image(systemName:"bolt.fill"); Text("Contrôle résistance · \(rameur.etatControle)").font(.caption.weight(.semibold)); Spacer() }.foregroundStyle(.black).padding(13).frame(maxWidth:.infinity,alignment:.leading).background(KSTheme.accent,in:RoundedRectangle(cornerRadius:14)) }
    if seance.sport == .rameur { VStack(alignment:.leading,spacing:7) { Text("TEST BLUETOOTH · FTMS").font(.caption.weight(.bold)); Text("État : \(rameur.etatControle) · Plage résistance : \(rameur.plageResistance.map { "\($0.lowerBound)…\($0.upperBound)" } ?? "—") · Plage puissance : \(rameur.plagePuissance.map { "\($0.lowerBound)…\($0.upperBound)" } ?? "—") · Échelle : \(rameur.echelle)").font(.caption); Text("Dernières commandes et indications").font(.caption.weight(.semibold)); ForEach(Array(rameur.journal.prefix(8).enumerated()),id:\.offset) { _, line in Text(line).font(.system(size:10,design:.monospaced)).frame(maxWidth:.infinity,alignment:.leading) } }.foregroundStyle(.black).padding(12).frame(maxWidth:.infinity,alignment:.leading).background(KSTheme.accent.opacity(0.18),in:RoundedRectangle(cornerRadius:14)) }
    HStack(spacing: 12) { Button(minuteur.enPause ? "Reprendre" : "Pause") { if minuteur.enPause { minuteur.reprendre(); if controleAutorise { rameur.demarrerControle(pour: bloc) } } else { minuteur.pause(); rameur.mettreEnPause() } }.buttonStyle(.bordered).controlSize(.large); Button("Bloc suivant") { minuteur.suivant() }.buttonStyle(.bordered).controlSize(.large); Button("Arrêter") { minuteur.terminer(); rameur.arreterControle(); showResume=true }.buttonStyle(.bordered).tint(.red).controlSize(.large) }.font(.subheadline.weight(.semibold))
   }.padding(16)
  }.background(KSTheme.canvas.ignoresSafeArea()).navigationTitle(seance.nom).navigationBarTitleDisplayMode(.inline).navigationDestination(isPresented:$showResume){ResumeView(seance:seance,minuteur:minuteur)}
   .onAppear { UIApplication.shared.isIdleTimerDisabled=true; rameur.definirAutorisation(controleAutorise); rameur.scanner(); if controleAutorise { rameur.demarrerControle(pour: seance.blocsDeplies.first) }; minuteur.surChangementDeBloc={Alertes.signaler(); rameur.changerBloc(minuteur.blocCourant)} }.onDisappear { UIApplication.shared.isIdleTimerDisabled=false }
   .onReceive(Timer.publish(every:0.5,on:.main,in:.common).autoconnect()) { _ in secondeUI=Date(); minuteur.maj(distance:rameur.metriques.distance); if minuteur.termine { showResume=true } }.onChange(of:phase) { v in if v == .active { minuteur.maj(distance:rameur.metriques.distance) } }
 }
 private func metric(_ title:String,value:String,unit:String,target:Int?,tolerance:Int,actual:Int? = nil)->some View { let judgment = juger(actual ?? metricInteger(value),cible:target,tolerance:tolerance); let color:Color = { switch judgment {case .aucun:return KSTheme.navy;case .sous:return .gray;case .dans:return Color(hex:0x16835D);case .auDessus:return Color(hex:0xC56A10)} }(); return VStack(alignment:.leading,spacing:5) { Text(title).font(.caption2.weight(.semibold)).foregroundStyle(KSTheme.muted).lineLimit(1).minimumScaleFactor(0.75); HStack(alignment:.firstTextBaseline,spacing:3) { Text(value).font(.system(.title3,design:.rounded,weight:.bold).monospacedDigit()).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.65); Text(unit).font(.system(size:9,weight:.medium)).foregroundStyle(KSTheme.muted).lineLimit(1) }; if let target=target { Text("Cible \(target)").font(.system(size:9,weight:.medium)).foregroundStyle(KSTheme.muted) } else { Text("\u{00a0}").font(.system(size:9)) } }.frame(maxWidth:.infinity,alignment:.leading).padding(11).frame(minHeight:85,alignment:.topLeading).background(KSTheme.surface,in:RoundedRectangle(cornerRadius:15)).overlay(RoundedRectangle(cornerRadius:15).stroke(KSTheme.border,lineWidth:1)) }
 private func metricInteger(_ value:String)->Int? { Int(value) }
}

struct ResumeView: View {
 @EnvironmentObject var stockage: Stockage; let seance: Seance; @ObservedObject var minuteur: Minuteur; @State private var rpe=5; @State private var saved=false
 var body: some View { Form { Section("Bilan") { LabeledContent("Durée",value:formatMMSS(minuteur.dureeEcoulee())); LabeledContent("Distance",value:minuteur.distanceTotale.map{String($0)+" m"} ?? "—"); Stepper("Effort perçu (RPE) : \(rpe)",value:$rpe,in:1...10) }; Button("Enregistrer dans l’historique") { stockage.ajouter(Enregistrement(sport:seance.sport,dureeSecondes:minuteur.dureeEcoulee(),distanceMetres:minuteur.distanceTotale,rpe:rpe,sessionId:seance.id,nom:seance.nom,type:seance.type,terminee:minuteur.dureeEcoulee()>=seance.dureeTotale,controleAccepte:false)); saved=true }.disabled(saved); if saved { Text("Séance enregistrée.") } }.navigationTitle("Résumé") }
}
struct HistoriqueView: View {
 @EnvironmentObject var stockage: Stockage
 var body: some View { List { ForEach(stockage.historique) { e in VStack(alignment:.leading,spacing:8) { HStack { Image(systemName:e.type == .hiit ? "bolt.fill" : "figure.mixed.cardio").foregroundStyle(KSTheme.accent); Text(e.nom).font(.headline); Spacer(); Text(e.terminee ? "Terminée" : "Interrompue").font(.caption.weight(.semibold)).foregroundStyle(e.terminee ? Color(hex:0x16835D) : KSTheme.muted) }; Text("\(e.date.formatted(date:.abbreviated,time:.shortened)) · \(e.sport.libelle) · \(formatMMSS(e.dureeSecondes))").font(.caption).foregroundStyle(.secondary); Text("Distance : \(e.distanceMetres.map{String($0)+" m"} ?? "—") · RPE \(e.rpe.map(String.init) ?? "—")").font(.caption).foregroundStyle(.secondary); if let url=try? e.exporter() { ShareLink(item:url) { Label("Exporter en JSON",systemImage:"square.and.arrow.up").font(.caption.weight(.semibold)) } } }.padding(12).listRowSeparator(.hidden).listRowBackground(Color.clear) } }.scrollContentBackground(.hidden).background(KSTheme.canvas).navigationTitle("Historique") }
}
