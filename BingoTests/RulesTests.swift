import XCTest
@testable import Bingo

final class RulesTests: XCTestCase {
    func testTenLines() {
        XCTAssertEqual(BingoRules.lines.count, 10)
        XCTAssertTrue(BingoRules.lines.contains([0, 1, 2, 3]))
        XCTAssertTrue(BingoRules.lines.contains([0, 4, 8, 12]))
        XCTAssertTrue(BingoRules.lines.contains([0, 5, 10, 15]))
        XCTAssertTrue(BingoRules.lines.contains([3, 6, 9, 12]))
        XCTAssertTrue(BingoRules.lines.allSatisfy { $0.count == 4 })
    }

    func testRowColumnAndDiagonal() {
        XCTAssertEqual(BingoRules.completedLines(Fixtures.card(done: [4, 5, 6, 7])), [[4, 5, 6, 7]])
        XCTAssertEqual(BingoRules.completedLines(Fixtures.card(done: [2, 6, 10, 14])), [[2, 6, 10, 14]])
        XCTAssertEqual(BingoRules.completedLines(Fixtures.card(done: [3, 6, 9, 12])), [[3, 6, 9, 12]])
        XCTAssertTrue(BingoRules.completedLines(Fixtures.card(done: [0, 1, 2])).isEmpty)
    }

    func testEmptySquaresNeverCount() {
        let card = Fixtures.card(done: [0, 1, 2, 3], titled: [0, 1, 2])
        XCTAssertTrue(BingoRules.completedLines(card).isEmpty)
        XCTAssertFalse(BingoRules.isBlackout(Fixtures.card(done: Set(0..<16), titled: Set(0..<15))))
    }

    func testBlackout() {
        let card = Fixtures.card(done: Set(0..<16))
        XCTAssertTrue(BingoRules.isBlackout(card))
        XCTAssertEqual(BingoRules.completedLines(card).count, 10)
        XCTAssertEqual(BingoRules.winningSquares(card).count, 16)
    }

    func testOneAway() {
        let card = Fixtures.card(done: [0, 1, 2])
        XCTAssertTrue(BingoRules.oneAway(card).contains(3))
        let missingGoal = Fixtures.card(done: [0, 1, 2], titled: Set(0..<16).subtracting([3]))
        XCTAssertFalse(BingoRules.oneAway(missingGoal).contains(3))
    }

    func testEvents() {
        let before = Fixtures.card(done: [0, 1, 2])
        XCTAssertEqual(BingoRules.event(from: before, to: Fixtures.card(done: [0, 1, 2, 3])), .bingo(newLines: 1))
        XCTAssertEqual(BingoRules.event(from: before, to: before), .none)
        XCTAssertEqual(BingoRules.event(from: Fixtures.card(done: [0, 1, 2, 3]), to: before), .none)
        let almost = Fixtures.card(done: Set(0..<15))
        XCTAssertEqual(BingoRules.event(from: almost, to: Fixtures.card(done: Set(0..<16))), .blackout)
        let corner = Fixtures.card(done: [1, 2, 3, 4, 8, 12, 5, 10, 15])
        XCTAssertEqual(BingoRules.event(from: corner, to: Fixtures.card(done: [0, 1, 2, 3, 4, 8, 12, 5, 10, 15])), .bingo(newLines: 3))
    }

    func testWrongSizeIsSafe() {
        XCTAssertTrue(BingoRules.completedLines([]).isEmpty)
        XCTAssertFalse(BingoRules.isBlackout([]))
        XCTAssertTrue(BingoRules.oneAway([SquareState()]).isEmpty)
    }
}

final class StatsTests: XCTestCase {
    func testCounts() {
        var card = Fixtures.card(done: [0, 1, 2, 3], titled: Set(0..<12))
        card[4].status = .failed
        card[5].status = .notStarted
        let s = Stats.card(card)
        XCTAssertEqual(s.total, 12)
        XCTAssertEqual(s.completed, 4)
        XCTAssertEqual(s.failed, 1)
        XCTAssertEqual(s.notStarted, 1)
        XCTAssertEqual(s.inProgress, 6)
        XCTAssertEqual(s.empty, 4)
        XCTAssertEqual(s.lines, 1)
        XCTAssertEqual(s.completionRate, 33)
        XCTAssertFalse(s.blackout)
        XCTAssertEqual(s.byCategory.values.reduce(0) { $0 + $1.total }, 12)
    }

    func testPercentRoundsLikeTheWebVersion() {
        XCTAssertEqual(Stats.percent(1, of: 3), 33)
        XCTAssertEqual(Stats.percent(2, of: 3), 67)
        XCTAssertEqual(Stats.percent(1, of: 8), 13)
        XCTAssertEqual(Stats.percent(0, of: 0), 0)
    }
}

final class RolloverTests: XCTestCase {
    private func date(_ y: Int, _ m: Int) -> Date {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = 15
        return Calendar(identifier: .gregorian).date(from: c)!
    }

    func testSuggestedYear() {
        let cal = Calendar(identifier: .gregorian)
        XCTAssertEqual(YearRollover.suggestedYear(now: date(2026, 3), calendar: cal), 2026)
        XCTAssertEqual(YearRollover.suggestedYear(now: date(2026, 10), calendar: cal), 2026)
        XCTAssertEqual(YearRollover.suggestedYear(now: date(2026, 11), calendar: cal), 2027)
        XCTAssertEqual(YearRollover.suggestedYear(now: date(2026, 12), calendar: cal), 2027)
    }

    func testCarryOver() {
        var card = Fixtures.card(done: [0, 1], titled: Set(0..<10))
        card[2].status = .failed
        let next = YearRollover.carryOver(card)
        XCTAssertEqual(next.count, 16)
        XCTAssertFalse(next[0].hasGoal)
        XCTAssertFalse(next[1].hasGoal)
        XCTAssertEqual(next[2].title, card[2].title)
        XCTAssertEqual(next[2].status, .notStarted)
        XCTAssertEqual(next[2].category, card[2].category)
        XCTAssertTrue(next[3...9].allSatisfy { $0.hasGoal && $0.status == .notStarted })
        XCTAssertTrue(next[10...].allSatisfy { !$0.hasGoal })
    }
}

final class IdeasTests: XCTestCase {
    func testEveryCategoryButOtherHasIdeas() {
        for cat in GoalCategory.allCases where cat != .other {
            XCTAssertFalse(GoalIdeas.ideas(in: cat).isEmpty, "\(cat)")
        }
        XCTAssertEqual(Set(GoalIdeas.all.map(\.id)).count, GoalIdeas.all.count, "duplicate ideas")
        XCTAssertGreaterThanOrEqual(GoalIdeas.all.count, BingoRules.squareCount)
    }

    func testFillOnlyTouchesEmptySquaresAndAvoidsDuplicates() {
        var card = Fixtures.card(titled: [0, 5])
        card[0].title = GoalIdeas.all[0].title
        var rng = SystemRandomNumberGenerator()
        let filled = GoalIdeas.fill(card, using: &rng)
        XCTAssertEqual(filled[0], card[0])
        XCTAssertEqual(filled[5], card[5])
        XCTAssertTrue(filled.allSatisfy(\.hasGoal))
        XCTAssertEqual(Set(filled.map { $0.title.lowercased() }).count, 16)
    }
}

final class CategoryTests: XCTestCase {
    func testResolveFallsBackToBuiltInThenOther() {
        let custom = CategoryInfo(id: "C1", name: "Custom", colorHex: "#123456", symbol: "star.fill")
        XCTAssertEqual(CategoryInfo.resolve("C1", in: [custom]), custom)
        XCTAssertEqual(CategoryInfo.resolve("health", in: [custom]).name, GoalCategory.health.label)
        XCTAssertEqual(CategoryInfo.resolve("gone", in: [custom]), .fallback)
        XCTAssertEqual(CategoryInfo.resolve(nil, in: []), .fallback)
    }

    func testMinimums() {
        var health = CategoryInfo.builtIn(.health)
        health.minimum = 3
        var other = CategoryInfo.builtIn(.adventure)
        other.minimum = 1
        var card = Fixtures.card(titled: [0, 1, 2])
        for i in 0..<3 { card[i].category = health }
        let result = CategoryRules.minimums(card, categories: [health, other, .builtIn(.home)])
        XCTAssertEqual(result.count, 2, "categories without a minimum are skipped")
        XCTAssertTrue(result[0].met)
        XCTAssertEqual(result[1].have, 0)
        XCTAssertFalse(result[1].met)
    }

    func testSanitizeClampsMinimumsToTheCard() {
        let list = [
            CategoryInfo(id: "a", name: "  A ", colorHex: "bad", symbol: "", minimum: 10),
            CategoryInfo(id: "a", name: "Dupe", colorHex: "#000000", symbol: "x", minimum: 1),
            CategoryInfo(id: "b", name: "", colorHex: "#000000", symbol: "x", minimum: 1),
            CategoryInfo(id: "c", name: "C", colorHex: "#000000", symbol: "x", minimum: 10),
        ]
        let clean = CategoryRules.sanitized(list)
        XCTAssertEqual(clean.map(\.id), ["a", "c"])
        XCTAssertEqual(clean[0].name, "A")
        XCTAssertEqual(clean[0].colorHex, GoalCategory.other.hex)
        XCTAssertEqual(clean[0].symbol, "star.fill")
        XCTAssertEqual(CategoryRules.totalMinimum(clean), BingoRules.squareCount)
    }

    func testEmoji() {
        XCTAssertTrue(Emoji.isSingle("🎉"))
        XCTAssertTrue(Emoji.isSingle("❤️"))
        XCTAssertTrue(Emoji.isSingle("👍🏽"))
        XCTAssertFalse(Emoji.isSingle("a"))
        XCTAssertFalse(Emoji.isSingle("1"))
        XCTAssertFalse(Emoji.isSingle("🎉🎉"))
        XCTAssertFalse(Emoji.isSingle(""))
    }

    func testAvatarGradientIsStable() {
        XCTAssertEqual(AvatarView.gradient(for: "Sample Person A").0, AvatarView.gradient(for: "Sample Person A").0)
    }
}
