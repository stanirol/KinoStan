import SwiftUI
@main struct KinoStanApp: App {
 @StateObject private var stockage = Stockage()
 @AppStorage("kinostan.darkMode") private var darkMode = false
 init() { Alertes.preparer() }
 var body: some Scene { WindowGroup { AccueilView().environmentObject(stockage).preferredColorScheme(darkMode ? .dark : .light) } }
}
