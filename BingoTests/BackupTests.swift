import CoreData
import XCTest
@testable import Bingo

final class BackupTests: XCTestCase {
    private func sampleFile() -> BackupFile {
        let goal = BackupFile.GoalDTO(
            id: UUID(), square: 3, title: "Sample goal", notes: "Sample notes",
            category: GoalCategory.health.rawValue, status: GoalStatus.completed.rawValue,
            updatedAt: Date(timeIntervalSince1970: 1_780_000_000), completedAt: nil,
            entries: [BackupFile.EntryDTO(id: UUID(), note: "Step one", timestamp: Date(timeIntervalSince1970: 1_779_000_000), photo: nil)]
        )
        let board = BackupFile.BoardDTO(
            id: UUID(), year: 2027, title: "Sample card",
            createdAt: Date(timeIntervalSince1970: 1_778_000_000), archivedAt: nil, goals: [goal]
        )
        return BackupFile(exportedAt: Date(timeIntervalSince1970: 1_781_000_000), boards: [board])
    }

    func testRoundTrip() throws {
        let file = sampleFile()
        let back = try BackupFile.decode(try file.encoded())
        XCTAssertEqual(back.boards.count, 1)
        XCTAssertEqual(back.boards[0].goals[0].title, "Sample goal")
        XCTAssertEqual(back.boards[0].goals[0].completedAt, file.boards[0].goals[0].updatedAt, "completed goals get a finish date")
        XCTAssertEqual(back.boards[0].goals[0].entries.count, 1)
    }

    func testRejectsOtherFiles() {
        XCTAssertThrowsError(try BackupFile.decode(Data("not json".utf8))) {
            XCTAssertEqual($0 as? BackupFile.ImportError, .unreadable)
        }
        var other = sampleFile()
        other.format = "something-else"
        XCTAssertThrowsError(try BackupFile.decode(try other.encoded())) {
            XCTAssertEqual($0 as? BackupFile.ImportError, .wrongFormat)
        }
        var newer = sampleFile()
        newer.version = BackupFile.currentVersion + 1
        XCTAssertThrowsError(try BackupFile.decode(try newer.encoded())) {
            XCTAssertEqual($0 as? BackupFile.ImportError, .newerVersion)
        }
    }

    func testSanitizesHostileInput() {
        var file = sampleFile()
        var g = file.boards[0].goals[0]
        g.title = String(repeating: "x", count: 5_000) + "\u{0007}"
        g.status = "HACKED"
        g.category = "nope"
        var dupe = g
        dupe.id = UUID()
        dupe.updatedAt = .distantPast
        var outOfRange = g
        outOfRange.square = 99
        var blank = g
        blank.square = 4
        blank.title = "   "
        file.boards[0].goals = [g, dupe, outOfRange, blank]
        var badYear = file.boards[0]
        badYear.id = UUID()
        badYear.year = 99_999
        file.boards.append(badYear)

        let clean = file.sanitized()
        XCTAssertEqual(clean.boards.count, 1)
        let goals = clean.boards[0].goals
        XCTAssertEqual(goals.count, 1)
        XCTAssertEqual(goals[0].id, g.id, "newest goal wins a square")
        XCTAssertEqual(goals[0].title.count, Limits.titleChars)
        XCTAssertEqual(goals[0].status, GoalStatus.notStarted.rawValue)
        XCTAssertEqual(goals[0].category, GoalCategory.other.rawValue)
        XCTAssertNil(goals[0].completedAt)
    }

    func testCleanText() {
        XCTAssertEqual(Clean.text("  hi\u{0000}there\n  ", max: 50), "hithere")
        XCTAssertEqual(Clean.text("a\nb", max: 50, multiline: true), "a\nb")
        XCTAssertEqual(Clean.text("abcdef", max: 3), "abc")
    }
}

final class LegacyImportTests: XCTestCase {
    func testReadsWebExport() throws {
        let members = try LegacyImport.members(from: Data(Fixtures.legacyJSON.utf8), year: 2026)
        XCTAssertEqual(members.count, 1, "people with no goals are skipped")
        let board = members[0].board
        XCTAssertEqual(board.year, 2026)
        XCTAssertEqual(board.goals.map(\.square), [0, 2, 3], "grid position is the square; blank goals are dropped")

        let race = board.goals[0]
        XCTAssertEqual(race.status, GoalStatus.completed.rawValue)
        XCTAssertEqual(race.category, GoalCategory.health.rawValue)
        XCTAssertNotNil(race.completedAt)
        XCTAssertEqual(race.entries.map(\.note), ["Halfway there"])
        XCTAssertTrue(race.entries.allSatisfy { $0.photo == nil })

        XCTAssertEqual(board.goals[1].category, GoalCategory.adventure.rawValue)
        XCTAssertEqual(board.goals[2].status, GoalStatus.notStarted.rawValue)
        XCTAssertEqual(board.goals[2].category, GoalCategory.other.rawValue)
    }

    func testRejectsGarbage() {
        XCTAssertThrowsError(try LegacyImport.members(from: Data("[]".utf8), year: 2026))
        XCTAssertThrowsError(try LegacyImport.members(from: Data(#"{"familyMembers":[]}"#.utf8), year: 2026)) {
            XCTAssertEqual($0 as? LegacyImport.Failure, .noMembers)
        }
    }

    func testDates() {
        XCTAssertNotNil(LegacyImport.date("2026-03-01T12:00:00.000Z"))
        XCTAssertNotNil(LegacyImport.date("2026-03-01T12:00:00Z"))
        XCTAssertNotNil(LegacyImport.date("2026-03-01 12:00:00"))
        XCTAssertEqual(LegacyImport.date(NSNumber(value: 1_767_225_600_000))?.timeIntervalSince1970, 1_767_225_600)
        XCTAssertNil(LegacyImport.date("yesterday"))
    }

    func testCategoryGuesses() {
        XCTAssertEqual(LegacyImport.category(named: "Health & Fitness"), .health)
        XCTAssertEqual(LegacyImport.category(named: "Travel"), .adventure)
        XCTAssertEqual(LegacyImport.category(named: "Around the House"), .home)
        XCTAssertEqual(LegacyImport.category(named: "Misc"), .other)
    }
}

final class StoreTests: XCTestCase {
    private let me = Owner(id: "sample-owner", name: "Sample Person A")
    private let other = Owner(id: "sample-other", name: "Sample Person B")

    func testCreateFillAndRollOver() throws {
        let p = Persistence(inMemory: true)
        XCTAssertEqual(p.mode, .inMemory)
        let board = BoardStore.createBoard(year: 2027, owner: me, in: p)
        XCTAssertEqual(board.squares.compactMap { $0 }.count, 16)
        XCTAssertFalse(board.snapshot.contains(where: \.hasGoal))

        BoardStore.fillWithIdeas(board, in: p)
        XCTAssertTrue(board.snapshot.allSatisfy(\.hasGoal))

        let first = try XCTUnwrap(board.squares[0])
        first.status = .completed
        XCTAssertNotNil(first.completedAt)

        let next = BoardStore.rollOver(board, toYear: 2028, carryUnfinished: true, owner: me, in: p)
        XCTAssertTrue(board.isArchived)
        XCTAssertEqual(next.yearValue, 2028)
        XCTAssertFalse(next.snapshot[0].hasGoal)
        XCTAssertEqual(next.snapshot[1].title, board.snapshot[1].title)
        XCTAssertEqual(BoardStore.current(in: BoardStore.allBoards(p.context), owner: me), next)
        XCTAssertNil(BoardStore.current(in: BoardStore.allBoards(p.context), owner: other))
    }

    func testExportImportIsIdempotentAndOnlyMine() throws {
        let source = Persistence(inMemory: true)
        let board = BoardStore.createBoard(year: 2027, owner: me, in: source)
        let third = try XCTUnwrap(board.squares[2])
        third.titleText = "Sample goal"
        BoardStore.createBoard(year: 2027, owner: other, in: source)
        BoardStore.save(source.context)
        let data = try BoardStore.exportFile(me, in: source.context)

        let target = Persistence(inMemory: true)
        let file = try BackupFile.decode(data)
        XCTAssertEqual(file.boards.count, 1, "someone else's card isn't exported")
        XCTAssertEqual(BoardStore.importBoards(file.boards, owner: me, in: target), 1)
        XCTAssertEqual(BoardStore.importBoards(file.boards, owner: me, in: target), 0)
        let imported = try XCTUnwrap(BoardStore.allBoards(target.context).first)
        XCTAssertEqual(imported.snapshot[2].title, "Sample goal")
        XCTAssertEqual(imported.ownerID, me.id)
    }

    func testFamilyJoinLeaveAndReactions() throws {
        let p = Persistence(inMemory: true)
        let mine = BoardStore.createBoard(year: 2027, owner: me, in: p)
        let family = BoardStore.createFamily(named: "  Sample Family  ", bringing: mine, in: p)
        XCTAssertEqual(family.displayName, "Sample Family")
        XCTAssertEqual(mine.family, family)

        let theirs = BoardStore.createBoard(year: 2027, owner: other, family: family, in: p)
        XCTAssertEqual(family.allBoards.count, 2)

        let goal = BoardStore.goal(at: 0, on: theirs, in: p)
        goal.titleText = "Sample goal"
        BoardStore.toggleReaction("🎉", on: goal, by: me, in: p)
        BoardStore.toggleReaction("🔥", on: goal, by: me, in: p)
        BoardStore.toggleReaction("🎉", on: goal, by: other, in: p)
        XCTAssertEqual(goal.allReactions.count, 3)
        BoardStore.toggleReaction("🎉", on: goal, by: me, in: p)
        XCTAssertEqual(goal.allReactions.count, 2, "second tap removes my reaction")
        BoardStore.toggleReaction("💩", on: goal, by: me, in: p)
        XCTAssertEqual(goal.allReactions.count, 2, "only the built-in emoji are allowed")

        let solo = BoardStore.leave(mine, in: p)
        XCTAssertNil(solo.family)
        XCTAssertEqual(family.allBoards.count, 1)
    }

    func testReassignOwner() {
        let p = Persistence(inMemory: true)
        let local = Owner(id: "local-sample", name: "Sample Person A")
        let board = BoardStore.createBoard(year: 2027, owner: local, in: p)
        let goal = BoardStore.goal(at: 3, on: board, in: p)
        BoardStore.toggleReaction("👏", on: goal, by: local, in: p)
        BoardStore.reassignOwner(from: local.id, to: me, in: p)
        XCTAssertEqual(board.ownerID, me.id)
        XCTAssertEqual(goal.allReactions.first?.memberID, me.id)
    }

    func testIdentityStartsWithLocalStandIn() {
        let defaults = UserDefaults(suiteName: "sample-\(UUID().uuidString)")!
        let identity = Identity(defaults: defaults)
        XCTAssertFalse(identity.isResolved)
        XCTAssertEqual(identity.owner.name, "Me")
        identity.displayName = "Sample Person A"
        XCTAssertEqual(Identity(defaults: defaults).owner, identity.owner, "persists across launches")
    }
}
