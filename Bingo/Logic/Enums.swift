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
