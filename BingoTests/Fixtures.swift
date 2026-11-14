import Foundation
@testable import Bingo

/// Placeholder data only. Never put real cards, names or exports in tests.
enum Fixtures {
    static func card(done: Set<Int> = [], titled: Set<Int> = Set(0..<16), status: GoalStatus = .inProgress) -> [SquareState] {
        (0..<BingoRules.squareCount).map { i in
            guard titled.contains(i) else { return SquareState() }
            return SquareState(
                title: "Sample goal \(i + 1)",
                status: done.contains(i) ? .completed : status,
                category: GoalCategory.allCases[i % GoalCategory.allCases.count]
            )
        }
    }

    static let legacyJSON = """
    {
      "version": 7,
      "syncVersion": 3,
      "globalCategories": [
        { "id": "cat-a", "name": "Fitness", "color": "#ef4444", "requiredCount": 1 },
        { "id": "cat-b", "name": "Travel", "color": "#0ea5e9", "requiredCount": 1 }
      ],
      "familyMembers": [
        {
          "id": "m1",
          "name": "Sample Person A",
          "grid": [
            { "id": "g1", "title": "Run a sample race", "status": "COMPLETED", "category": "cat-a", "notes": "sample note", "lastUpdated": "2026-03-01T12:00:00.000Z",
              "images": [{ "id": "i1", "thumbnailUrl": "/uploads/sample.jpg", "fullUrl": "/uploads/sample.jpg" }],
              "completions": [{ "id": "c1", "note": "Halfway there", "timestamp": "2026-02-01T08:00:00.000Z", "reactions": [] }],
              "reactions": [] },
            { "id": "g2", "title": "", "status": "NOT_STARTED", "category": null, "notes": "", "lastUpdated": "2026-01-01 00:00:00" },
            { "id": "g3", "title": "Visit a sample park", "status": "IN_PROGRESS", "category": "cat-b", "notes": "", "lastUpdated": "2026-01-02 10:00:00" },
            { "id": "g4", "title": "Something odd", "status": "BOGUS", "category": "missing", "notes": "", "lastUpdated": 1767225600000 }
          ]
        },
        { "id": "m2", "name": "Sample Person B", "grid": [] }
      ]
    }
    """
}
