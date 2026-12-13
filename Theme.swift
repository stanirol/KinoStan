import SwiftUI
import UIKit

/// Palette originale KinoStan, conçue pour rester lisible en plein jour.
enum KSTheme {
    static let accent = Color(hex: 0xFFBF0F)
    static let navy = adaptive(light: 0x111111, dark: 0x111111)
    static let surface = adaptive(light: 0xFFFFFF, dark: 0xFFFFFF)
    static let canvas = adaptive(light: 0xFFF9E8, dark: 0xFFF9E8)
    static let ink = adaptive(light: 0x111111, dark: 0x111111)
    static let muted = adaptive(light: 0x5C5542, dark: 0x5C5542)
    static let border = adaptive(light: 0xD8C98D, dark: 0xD8C98D)
    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
    static func block(_ type: TypeBloc) -> Color {
        switch type { case .echauffement: return Color(hex: 0xD99800); case .effort: return Color(hex: 0xFFBF0F); case .recup: return Color(hex: 0x938B73); case .retour_calme: return Color(hex: 0xFFBF0F) }
    }
    static func card() -> some ViewModifier { KSCardStyle() }
}
struct KSCardStyle: ViewModifier {
    func body(content: Content) -> some View { content.padding(16).background(Color(uiColor: .secondarySystemGroupedBackground)).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(KSTheme.border.opacity(0.8), lineWidth: 1)) }
}
extension View { func ksCard() -> some View { modifier(KSCardStyle()) } }
extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double((hex >> 16) & 255)/255, green: Double((hex >> 8) & 255)/255, blue: Double(hex & 255)/255, opacity: 1) }
}
