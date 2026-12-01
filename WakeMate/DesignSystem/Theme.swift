import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

enum WM {
    static let sunrise = Color(hex: 0xFF8A3D)
    static let coral   = Color(hex: 0xFF6B57)
    static let amber   = Color(hex: 0xFFB84D)
    static let navy    = Color(hex: 0x0E1A36)
    static let navySoft = Color(hex: 0x1B2A4E)
    static let cream   = Color(hex: 0xFFF6E9)

    /// Cream in light mode, midnight navy in dark mode.
    static let background = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: 0x0E1A36)) : UIColor(Color(hex: 0xFFF6E9)) })
    static let card = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: 0x1B2A4E)) : .white })
    static let ink = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: 0xFFF6E9)) : UIColor(Color(hex: 0x0E1A36)) })

    static let sunriseGradient = LinearGradient(colors: [amber, sunrise, coral], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct BoardTheme {
    let light: Color, dark: Color, highlight: Color, pieceLight: Color, pieceDark: Color
    static let sunrise = BoardTheme(light: Color(hex: 0xF6DDB8), dark: Color(hex: 0xD98E5A), highlight: Color(hex: 0xFFE066).opacity(0.75),
                                    pieceLight: Color(hex: 0xFFFDF8), pieceDark: Color(hex: 0x1B2A4E))
    static let midnight = BoardTheme(light: Color(hex: 0x8DA0C8), dark: Color(hex: 0x3B4F82), highlight: Color(hex: 0xFFB84D).opacity(0.7),
                                     pieceLight: Color.white, pieceDark: Color(hex: 0x0E1A36))
    /// Maximum contrast; also avoids relying on hue alone.
    static let highContrast = BoardTheme(light: .white, dark: Color(hex: 0x555555), highlight: Color.yellow.opacity(0.85),
                                         pieceLight: Color(hex: 0xFFFFFF), pieceDark: .black)
}

struct WMCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(16).background(WM.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
    }
}

struct WMPrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(.headline, design: .rounded)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52).background(WM.sunriseGradient, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

struct WMSecondaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(WM.ink)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(WM.ink.opacity(configuration.isPressed ? 0.14 : 0.08), in: Capsule())
    }
}

extension BoardTheme {
    static let names = ["sunrise", "midnight", "highContrast"]
    static func named(_ n: String) -> BoardTheme {
        switch n { case "midnight": return .midnight; case "highContrast": return .highContrast; default: return .sunrise }
    }
}
