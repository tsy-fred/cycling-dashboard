import SwiftUI

enum AppRadius {
    static let stat: CGFloat = 16
    static let card: CGFloat = 12
    static let control: CGFloat = 8
    static let pill: CGFloat = 5
    static let tag: CGFloat = 4
}

enum AppSpace {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 6
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
}

enum AppTheme {
    static var isDark: Bool {
        switch UserDefaults.standard.string(forKey: "appearance") {
        case AppearancePreference.light.rawValue: return false
        case AppearancePreference.dark.rawValue: return true
        default: return UserDefaults.standard.object(forKey: "darkMode") as? Bool ?? false
        }
    }

    static var background: Color { isDark ? Color(hex: "#161719") : Color(hex: "#F6F6F5") }
    static var surface: Color { isDark ? Color(hex: "#222326") : Color(hex: "#FFFFFF") }
    static var surfaceHover: Color { isDark ? Color(hex: "#25292F") : Color(hex: "#F5F5F7") }
    static var primary: Color { Color(hex: "#FA681E") }
    static var accentInk: Color { isDark ? Color(hex: "#FFA269") : Color(hex: "#AD4209") }
    static var action: Color { Color(hex: "#BF4608") }
    static var accentWash: Color { primary.opacity(isDark ? 0.20 : 0.105) }
    static var secondary: Color { Color(hex: "#289D91") }
    static var accentYellow: Color { Color(hex: "#FFB800") }
    static var accentBlue: Color { Color(hex: "#3B8DFF") }
    static var text: Color { isDark ? Color(hex: "#FFFFFF") : Color(hex: "#1C1C1E") }
    static var textMuted: Color { isDark ? Color(hex: "#ADB0B9") : Color(hex: "#65666C") }
    static var border: Color { isDark ? Color(hex: "#2E333B") : Color(hex: "#D1D1D6") }
    static var success: Color { Color(hex: "#22C55E") }
    static var danger: Color { Color(hex: "#EF4444") }

    // 语义状态色（浅底深字 / 深底亮字，确保可读对比度）
    static var okBg: Color { isDark ? Color(hex: "#163022") : Color(hex: "#E8F7EE") }
    static var okInk: Color { isDark ? Color(hex: "#6EE7B7") : Color(hex: "#166534") }
    static var waitBg: Color { isDark ? Color(hex: "#352811") : Color(hex: "#FEF3DC") }
    static var waitInk: Color { isDark ? Color(hex: "#FCD34D") : Color(hex: "#92400E") }
    static var badBg: Color { isDark ? Color(hex: "#3B181A") : Color(hex: "#FEECEC") }
    static var badInk: Color { isDark ? Color(hex: "#FCA5A5") : Color(hex: "#B42318") }
    static var neutralSoftBg: Color { isDark ? Color.white.opacity(0.08) : Color(hex: "#F1F1F3") }

    // 表面层级、细边与底轨（严格跟随 AppTheme.isDark）
    static var hairline: Color { isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.07) }
    static var divider: Color { isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07) }
    static var track: Color { isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08) }
    static var selectionWash: Color { isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.065) }
    static var cellSubtle: Color { isDark ? Color.white.opacity(0.04) : Color.black.opacity(0.03) }
    static var cellMuted: Color { isDark ? Color.white.opacity(0.02) : Color.black.opacity(0.015) }

    // 图表辅助色
    static var chartMutedBar: Color { isDark ? Color(hex: "#3E414A") : Color(hex: "#D8DAE0") }
    static var chartGridLine: Color { border.opacity(isDark ? 0.55 : 0.45) }
}

extension View {
    func cardStyle(radius: CGFloat = AppRadius.card) -> some View {
        self
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(AppTheme.hairline, lineWidth: 1)
            )
    }
}

extension Font {
    static let dashboardTitle: Font = .system(size: 20, weight: .semibold)
    static let cardValue: Font = .system(size: 28, weight: .semibold)
    static let cardLabel: Font = .system(size: 12, weight: .medium)
    static let sectionTitle: Font = .system(size: 16, weight: .semibold)
}
