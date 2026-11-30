import SwiftUI
import UIKit

/// The app's look, carried over from the web version: a blue → purple → indigo
/// brand gradient, white cards on a soft gray page (slate in dark mode), and
/// green / amber / red for done / in progress / missed.
enum Theme {
    // Brand
    static let blue = Color(hex: 0x2563EB)
    static let purple = Color(hex: 0x9333EA)
    static let indigo = Color(hex: 0x4338CA)
    static let violet = Color(hex: 0x7C5CF6)
    static let deep = Color(hex: 0x2E1065)
    static let lilac = Color(hex: 0xA78BFA)
    static let navy = Color(hex: 0x132647)

    // Status
    static let green = Color(hex: 0x10B981)
    static let amber = Color(hex: 0xF59E0B)
    static let gold = Color(hex: 0xFBBF24)
    static let red = Color(hex: 0xEF4444)

    // Surfaces
    static let page = Color(light: 0xF8FAFC, dark: 0x0F172A)
    static let card = Color(light: 0xFFFFFF, dark: 0x1E293B)
    static let cardRaised = Color(light: 0xF8FAFC, dark: 0x273449)
    static let border = Color(light: 0xE5E7EB, dark: 0x334155)
    static let subtle = Color(light: 0xF1F5F9, dark: 0x334155)
    static let ink = Color(light: 0x111827, dark: 0xF1F5F9)
    static let inkSoft = Color(light: 0x6B7280, dark: 0x94A3B8)

    static let brand = LinearGradient(colors: [blue, purple, indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let brandFlat = LinearGradient(colors: [blue, purple], startPoint: .leading, endPoint: .trailing)
    static let goldShine = LinearGradient(colors: [Color(hex: 0xFDE68A), gold, amber], startPoint: .top, endPoint: .bottom)

    static let confetti: [Color] = [amber, green, blue, purple, red, Color(hex: 0xF97316), Color(hex: 0xEC4899)]

    static func color(for status: GoalStatus) -> Color {
        switch status {
        case .notStarted: inkSoft
        case .inProgress: amber
        case .completed: green
        case .failed: red
        }
    }

    static func color(for category: CategoryInfo) -> Color { Color(hexString: category.colorHex) }

    static func color(for category: GoalCategory) -> Color { Color(hexString: category.hex) }

    /// Pastel square backgrounds, like the web app's status gradients.
    static func squareFill(for status: GoalStatus, hasGoal: Bool) -> LinearGradient {
        func g(_ a: Color, _ b: Color) -> LinearGradient { LinearGradient(colors: [a, b], startPoint: .topLeading, endPoint: .bottomTrailing) }
        guard hasGoal else { return g(Color(light: 0xF9FAFB, dark: 0x172033), Color(light: 0xF9FAFB, dark: 0x172033)) }
        switch status {
        case .completed: return g(Color(light: 0xF0FDF4, dark: 0x0F2E26), Color(light: 0xECFDF5, dark: 0x113A2E))
        case .inProgress: return g(Color(light: 0xFFFBEB, dark: 0x33270D), Color(light: 0xFEFCE8, dark: 0x3A2E10))
        case .failed: return g(Color(light: 0xFEF2F2, dark: 0x351A1F), Color(light: 0xFFF1F2, dark: 0x3B1B22))
        case .notStarted: return g(card, card)
        }
    }

    static func squareBorder(for status: GoalStatus, hasGoal: Bool) -> Color {
        guard hasGoal else { return Color(light: 0xE5E7EB, dark: 0x334155) }
        switch status {
        case .completed: return Color(light: 0x86EFAC, dark: 0x166534)
        case .inProgress: return Color(light: 0xFCD34D, dark: 0x92400E)
        case .failed: return Color(light: 0xFECACA, dark: 0x7F1D1D)
        case .notStarted: return Color(light: 0xE5E7EB, dark: 0x334155)
        }
    }

    static func squareText(for status: GoalStatus) -> Color {
        switch status {
        case .completed: Color(light: 0x14532D, dark: 0xBBF7D0)
        case .inProgress: Color(light: 0x78350F, dark: 0xFDE68A)
        case .failed: Color(light: 0xF87171, dark: 0xFCA5A5)
        case .notStarted: ink
        }
    }
}

extension Color {
    /// "#RRGGBB"; anything unreadable becomes gray.
    init(hexString: String) {
        let digits = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        self.init(hex: UInt32(digits, radix: 16) ?? 0x6B7280)
    }

    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// A color that switches with light and dark mode.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}
