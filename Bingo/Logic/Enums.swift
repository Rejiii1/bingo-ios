import Foundation

enum GoalStatus: String, Codable, CaseIterable, Identifiable {
    case notStarted = "NOT_STARTED"
    case inProgress = "IN_PROGRESS"
    case completed = "COMPLETED"
    case failed = "FAILED"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .notStarted: "Not started"
        case .inProgress: "In progress"
        case .completed: "Done"
        case .failed: "Missed"
        }
    }

    var symbol: String {
        switch self {
        case .notStarted: "circle"
        case .inProgress: "circle.lefthalf.filled"
        case .completed: "checkmark.circle.fill"
        case .failed: "xmark.circle"
        }
    }
}

enum GoalCategory: String, Codable, CaseIterable, Identifiable {
    case adventure, health, family, learning, home, creative, money, other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .adventure: "Adventure"
        case .health: "Health"
        case .family: "Family & Friends"
        case .learning: "Learning"
        case .home: "Home"
        case .creative: "Creative"
        case .money: "Money"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .adventure: "mountain.2.fill"
        case .health: "heart.fill"
        case .family: "person.2.fill"
        case .learning: "book.fill"
        case .home: "house.fill"
        case .creative: "paintbrush.fill"
        case .money: "banknote.fill"
        case .other: "star.fill"
        }
    }
}

extension GoalCategory {
    var hex: String {
        switch self {
        case .adventure: "#0EA5E9"
        case .health: "#EF4444"
        case .family: "#EC4899"
        case .learning: "#8B5CF6"
        case .home: "#F97316"
        case .creative: "#14B8A6"
        case .money: "#22C55E"
        case .other: "#6B7280"
        }
    }
}

/// A category as shown on a card. Families can edit their own list; cards
/// outside a family use the built-in set. Built-in categories use the
/// GoalCategory raw value as their id, so older goals still resolve.
struct CategoryInfo: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var colorHex: String
    var symbol: String
    var minimum: Int = 0

    static func builtIn(_ c: GoalCategory) -> CategoryInfo {
        CategoryInfo(id: c.rawValue, name: c.label, colorHex: c.hex, symbol: c.symbol)
    }

    static let defaults: [CategoryInfo] = GoalCategory.allCases.map(builtIn)
    static let fallback = builtIn(.other)

    /// Finds a category by id in a list, then among the built-ins.
    static func resolve(_ id: String?, in list: [CategoryInfo]) -> CategoryInfo {
        guard let id, !id.isEmpty else { return fallback }
        if let found = list.first(where: { $0.id == id }) { return found }
        if let c = GoalCategory(rawValue: id) { return builtIn(c) }
        return fallback
    }

    static let palette = ["#EF4444", "#F97316", "#F59E0B", "#22C55E", "#10B981", "#14B8A6",
                          "#0EA5E9", "#3B82F6", "#6366F1", "#8B5CF6", "#EC4899", "#6B7280"]
    static let symbols = ["star.fill", "heart.fill", "mountain.2.fill", "airplane", "figure.run", "book.fill",
                          "house.fill", "person.2.fill", "paintbrush.fill", "music.note", "fork.knife",
                          "banknote.fill", "leaf.fill", "graduationcap.fill", "gamecontroller.fill", "camera.fill"]
}

enum CategoryRules {
    struct Shortfall: Equatable {
        var category: CategoryInfo
        var have: Int
        var need: Int
        var met: Bool { have >= need }
    }

    /// How a card measures up against each category's minimum.
    static func minimums(_ squares: [SquareState], categories: [CategoryInfo]) -> [Shortfall] {
        categories.filter { $0.minimum > 0 }.map { cat in
            Shortfall(category: cat, have: squares.filter { $0.hasGoal && $0.category.id == cat.id }.count, need: cat.minimum)
        }
    }

    static func totalMinimum(_ categories: [CategoryInfo]) -> Int {
        categories.reduce(0) { $0 + max($1.minimum, 0) }
    }

    /// Trims names, drops blanks and duplicate ids, clamps minimums so they
    /// never add up to more than a card holds, and caps the list length.
    static func sanitized(_ list: [CategoryInfo]) -> [CategoryInfo] {
        var seen = Set<String>()
        var budget = BingoRules.squareCount
        var out: [CategoryInfo] = []
        for var c in list.prefix(Limits.categories) {
            c.name = Clean.text(c.name, max: Limits.categoryNameChars)
            guard !c.name.isEmpty, !c.id.isEmpty, seen.insert(c.id).inserted else { continue }
            if !c.colorHex.hasPrefix("#") || c.colorHex.count != 7 { c.colorHex = GoalCategory.other.hex }
            if c.symbol.isEmpty { c.symbol = "star.fill" }
            c.minimum = min(max(c.minimum, 0), budget)
            budget -= c.minimum
            out.append(c)
        }
        return out
    }
}
