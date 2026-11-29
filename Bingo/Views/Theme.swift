import SwiftUI

enum Theme {
    static let purple = Color(hex: 0x7C5CF6)
    static let deep = Color(hex: 0x2E1065)
    static let lilac = Color(hex: 0xA78BFA)
    static let amber = Color(hex: 0xF59E0B)
    static let gold = Color(hex: 0xFBBF24)
    static let green = Color(hex: 0x10B981)
    static let blue = Color(hex: 0x2563EB)
    static let red = Color(hex: 0xEF4444)
    static let confetti: [Color] = [amber, green, blue, purple, red, Color(hex: 0xF97316), Color(hex: 0xEC4899)]

    static func color(for status: GoalStatus) -> Color {
        switch status {
        case .notStarted: .secondary
        case .inProgress: blue
        case .completed: green
        case .failed: red
        }
    }

    static func color(for category: CategoryInfo) -> Color { Color(hexString: category.colorHex) }

    static func color(for category: GoalCategory) -> Color {
        switch category {
        case .adventure: Color(hex: 0x0EA5E9)
        case .health: Color(hex: 0xEF4444)
        case .family: Color(hex: 0xEC4899)
        case .learning: Color(hex: 0x8B5CF6)
        case .home: Color(hex: 0xF97316)
        case .creative: Color(hex: 0x14B8A6)
        case .money: Color(hex: 0x22C55E)
        case .other: Color(hex: 0x6B7280)
        }
    }

    static func fill(for status: GoalStatus, hasGoal: Bool) -> Color {
        guard hasGoal else { return Color(.secondarySystemGroupedBackground).opacity(0.6) }
        switch status {
        case .notStarted: return Color(.secondarySystemGroupedBackground)
        case .inProgress: return blue.opacity(0.14)
        case .completed: return green.opacity(0.18)
        case .failed: return red.opacity(0.12)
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
}
