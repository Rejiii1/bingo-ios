import Foundation

struct CardStats: Equatable {
    var total = 0
    var completed = 0
    var inProgress = 0
    var notStarted = 0
    var failed = 0
    var lines = 0
    var blackout = false
    var byCategory: [String: CategoryProgress] = [:]

    struct CategoryProgress: Equatable {
        var info: CategoryInfo = .fallback
        var total = 0
        var completed = 0
        var rate: Int { Stats.percent(completed, of: total) }
    }

    var completionRate: Int { Stats.percent(completed, of: total) }
    var empty: Int { BingoRules.squareCount - total }
}

enum Stats {
    /// Rounded half-up like the web version, so numbers match after migration.
    static func percent(_ part: Int, of whole: Int) -> Int {
        guard whole > 0 else { return 0 }
        return Int((Double(part) * 100 / Double(whole)).rounded())
    }

    static func card(_ squares: [SquareState]) -> CardStats {
        var s = CardStats()
        for sq in squares where sq.hasGoal {
            s.total += 1
            var cat = s.byCategory[sq.category.id] ?? CardStats.CategoryProgress(info: sq.category)
            cat.total += 1
            switch sq.status {
            case .completed:
                s.completed += 1
                cat.completed += 1
            case .inProgress: s.inProgress += 1
            case .failed: s.failed += 1
            case .notStarted: s.notStarted += 1
            }
            s.byCategory[sq.category.id] = cat
        }
        s.lines = BingoRules.completedLines(squares).count
        s.blackout = BingoRules.isBlackout(squares)
        return s
    }
}
