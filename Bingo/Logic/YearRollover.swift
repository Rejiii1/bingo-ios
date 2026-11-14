import Foundation

enum YearRollover {
    /// The year a new card should be for. From November on, people are planning
    /// next year, so default to that.
    static func suggestedYear(now: Date = Date(), calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.year, .month], from: now)
        let year = c.year ?? 2026
        return (c.month ?? 1) >= 11 ? year + 1 : year
    }

    /// Goals to carry onto a new card: everything not finished keeps its square
    /// and starts over; finished squares come back empty.
    static func carryOver(_ squares: [SquareState]) -> [SquareState] {
        squares.map { sq in
            guard sq.hasGoal, sq.status != .completed else { return SquareState() }
            return SquareState(title: sq.title, status: .notStarted, category: sq.category)
        }
    }
}
