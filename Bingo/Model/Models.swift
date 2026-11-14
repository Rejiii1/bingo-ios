import Foundation
import SwiftData

// CloudKit-compatible SwiftData models: every stored property has a default,
// relationships are optional, and there are no unique constraints. That lets the
// same store sync through the user's private iCloud database.

@Model
final class Board {
    var id: UUID = UUID()
    var year: Int = 0
    var title: String = ""
    var createdAt: Date = Date()
    var archivedAt: Date?
    @Relationship(deleteRule: .cascade, inverse: \Goal.board)
    var goals: [Goal]? = []

    init(year: Int, title: String = "") {
        self.year = year
        self.title = title
    }

    var isArchived: Bool { archivedAt != nil }

    var displayTitle: String { title.isEmpty ? "\(year) Bingo" : title }

    /// Goals ordered by square, one per square. If sync ever produces two goals for
    /// the same square, the most recently updated wins.
    var squares: [Goal?] {
        var out = [Goal?](repeating: nil, count: BingoRules.squareCount)
        for g in goals ?? [] where (0..<BingoRules.squareCount).contains(g.square) {
            if let existing = out[g.square], existing.updatedAt >= g.updatedAt { continue }
            out[g.square] = g
        }
        return out
    }

    var snapshot: [SquareState] {
        squares.map { g in
            guard let g else { return SquareState() }
            return SquareState(title: g.title, status: g.status, category: g.category)
        }
    }
}

@Model
final class Goal {
    var id: UUID = UUID()
    var square: Int = 0
    var title: String = ""
    var notes: String = ""
    var categoryRaw: String = GoalCategory.other.rawValue
    var statusRaw: String = GoalStatus.notStarted.rawValue
    var updatedAt: Date = Date()
    var completedAt: Date?
    var board: Board?
    @Relationship(deleteRule: .cascade, inverse: \LogEntry.goal)
    var entries: [LogEntry]? = []

    init(square: Int, title: String = "", category: GoalCategory = .other) {
        self.square = square
        self.title = title
        self.categoryRaw = category.rawValue
    }

    var status: GoalStatus {
        get { GoalStatus(rawValue: statusRaw) ?? .notStarted }
        set {
            statusRaw = newValue.rawValue
            completedAt = newValue == .completed ? (completedAt ?? Date()) : nil
            updatedAt = Date()
        }
    }

    var category: GoalCategory {
        get { GoalCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue; updatedAt = Date() }
    }

    var isEmpty: Bool { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var sortedEntries: [LogEntry] { (entries ?? []).sorted { $0.timestamp > $1.timestamp } }
}

/// A progress note on a goal, optionally with one photo. Photos are re-encoded
/// before they get here (no EXIF/GPS) and sync to iCloud as assets.
@Model
final class LogEntry {
    var id: UUID = UUID()
    var note: String = ""
    var timestamp: Date = Date()
    @Attribute(.externalStorage) var photo: Data?
    @Attribute(.externalStorage) var thumbnail: Data?
    var goal: Goal?

    init(note: String, photo: Data? = nil, thumbnail: Data? = nil, timestamp: Date = Date()) {
        self.note = note
        self.photo = photo
        self.thumbnail = thumbnail
        self.timestamp = timestamp
    }
}

enum BingoSchema {
    static let models: [any PersistentModel.Type] = [Board.self, Goal.self, LogEntry.self]
}
