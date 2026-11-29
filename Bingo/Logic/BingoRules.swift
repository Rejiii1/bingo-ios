import Foundation

/// Plain value used by the pure logic, so it can be tested without SwiftData.
struct SquareState: Equatable, Codable {
    var title: String = ""
    var status: GoalStatus = .notStarted
    var category: CategoryInfo = .fallback

    var hasGoal: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var isDone: Bool { hasGoal && status == .completed }
}

enum BingoRules {
    static let size = 4
    static let squareCount = size * size

    /// Rows, columns, then both diagonals. Same 4×4 rules as the web version.
    static let lines: [[Int]] = {
        let n = size
        let rows = (0..<n).map { r in (0..<n).map { r * n + $0 } }
        let cols = (0..<n).map { c in (0..<n).map { $0 * n + c } }
        let diag = (0..<n).map { $0 * n + $0 }
        let anti = (0..<n).map { $0 * n + (n - 1 - $0) }
        return rows + cols + [diag, anti]
    }()

    static func completedLines(_ squares: [SquareState]) -> [[Int]] {
        guard squares.count == squareCount else { return [] }
        return lines.filter { line in line.allSatisfy { squares[$0].isDone } }
    }

    static func winningSquares(_ squares: [SquareState]) -> Set<Int> {
        Set(completedLines(squares).flatMap { $0 })
    }

    static func isBlackout(_ squares: [SquareState]) -> Bool {
        squares.count == squareCount && squares.allSatisfy(\.isDone)
    }

    /// Squares that would finish a line if completed next, for "one away" hints.
    static func oneAway(_ squares: [SquareState]) -> Set<Int> {
        guard squares.count == squareCount else { return [] }
        var out = Set<Int>()
        for line in lines {
            let open = line.filter { !squares[$0].isDone }
            if open.count == 1, squares[open[0]].hasGoal { out.insert(open[0]) }
        }
        return out
    }

    enum Event: Equatable { case none, bingo(newLines: Int), blackout }

    /// What changed between two states of the same card, for the celebration.
    static func event(from old: [SquareState], to new: [SquareState]) -> Event {
        if isBlackout(new) && !isBlackout(old) { return .blackout }
        let gained = completedLines(new).count - completedLines(old).count
        return gained > 0 ? .bingo(newLines: gained) : .none
    }
}
