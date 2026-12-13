import SwiftUI
@main struct EntrainementIndoorApp:App{@StateObject private var stockage=Stockage();init(){Alertes.preparer()};var body:some Scene{WindowGroup{AccueilView().environmentObject(stockage).preferredColorScheme(.light)}}}
