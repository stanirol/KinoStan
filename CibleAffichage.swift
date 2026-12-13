import SwiftUI
enum Jugement {case aucun,sous,dans,auDessus;var couleur:Color{switch self{case .aucun:return .primary;case .sous:return .gray;case .dans:return .green;case .auDessus:return .orange}}}
func juger(_ valeur:Int?,cible:Int?,tolerance:Int)->Jugement{guard let v=valeur,let c=cible else{return .aucun};return abs(v-c)<=tolerance ? .dans:(v<c ? .sous:.auDessus)}
