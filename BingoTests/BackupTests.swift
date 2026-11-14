import SwiftData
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

@MainActor
final class StoreTests: XCTestCase {
    private func makeContext() -> ModelContext {
        let (container, mode) = Persistence.makeContainer(inMemory: true)
        XCTAssertEqual(mode, .inMemory)
        return ModelContext(container)
    }

    func testCreateFillAndRollOver() {
        let context = makeContext()
        let board = BoardStore.createBoard(year: 2027, in: context)
        XCTAssertEqual(board.squares.compactMap { $0 }.count, 16)
        XCTAssertFalse(board.snapshot.contains(where: \.hasGoal))

        BoardStore.fillWithIdeas(board, in: context)
        XCTAssertTrue(board.snapshot.allSatisfy(\.hasGoal))

        let first = try? XCTUnwrap(board.squares[0])
        first?.status = .completed
        XCTAssertNotNil(first?.completedAt)

        let next = BoardStore.rollOver(board, toYear: 2028, carryUnfinished: true, in: context)
        XCTAssertTrue(board.isArchived)
        XCTAssertEqual(next.year, 2028)
        XCTAssertFalse(next.snapshot[0].hasGoal)
        XCTAssertEqual(next.snapshot[1].title, board.snapshot[1].title)
        XCTAssertEqual(BoardStore.current(in: BoardStore.allBoards(context))?.id, next.id)
    }

    func testExportImportIsIdempotent() throws {
        let source = makeContext()
        let board = BoardStore.createBoard(year: 2027, in: source)
        let third = try XCTUnwrap(board.squares[2])
        third.title = "Sample goal"
        BoardStore.save(source)
        let data = try BoardStore.exportFile(source)

        let target = makeContext()
        let file = try BackupFile.decode(data)
        XCTAssertEqual(BoardStore.importBoards(file.boards, in: target), 1)
        XCTAssertEqual(BoardStore.importBoards(file.boards, in: target), 0)
        let imported = try XCTUnwrap(BoardStore.allBoards(target).first)
        XCTAssertEqual(imported.snapshot[2].title, "Sample goal")
    }
}
