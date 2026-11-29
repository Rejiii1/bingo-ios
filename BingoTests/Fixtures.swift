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
                category: .builtIn(GoalCategory.allCases[i % GoalCategory.allCases.count])
            )
        }
    }
}
