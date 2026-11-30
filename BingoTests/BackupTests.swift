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
        BoardStore.toggleReaction("abc", on: goal, by: me, in: p)
        XCTAssertEqual(goal.allReactions.count, 2, "only single emoji are allowed")
        BoardStore.toggleReaction("🦄", on: goal, by: other, in: p)
        XCTAssertEqual(goal.allReactions.count, 3, "any single emoji works")

        BoardStore.addEntry(note: "Halfway", to: goal, in: p)
        let entry = try XCTUnwrap(goal.sortedEntries.first)
        BoardStore.toggleReaction("👏", on: goal, entry: entry, by: me, in: p)
        XCTAssertEqual(entry.allReactions.count, 1)
        XCTAssertEqual(goal.allReactions.count, 3, "note reactions stay off the goal")

        XCTAssertEqual(family.categoryInfos.map(\.id), CategoryInfo.defaults.map(\.id), "new families start with the built-in categories")
        var cats = family.categoryInfos
        cats[0].minimum = 3
        cats.append(CategoryInfo(id: UUID().uuidString, name: " Road trips ", colorHex: "#3B82F6", symbol: "car.fill", minimum: 2))
        BoardStore.saveCategories(cats, for: family, in: p)
        XCTAssertEqual(family.categoryInfos.count, cats.count)
        XCTAssertEqual(family.categoryInfos.last?.name, "Road trips")
        XCTAssertEqual(CategoryRules.totalMinimum(family.categoryInfos), 5)
        BoardStore.saveCategories(Array(cats.dropFirst()), for: family, in: p)
        XCTAssertEqual(family.categoryInfos.count, cats.count - 1)

        let solo = try XCTUnwrap(BoardStore.leave(mine, in: p))
        XCTAssertNil(solo.family)
        XCTAssertEqual(family.allBoards.count, 1)
    }

    func testManagedCardForSomeoneWithoutAPhone() {
        let p = Persistence(inMemory: true)
        let mine = BoardStore.createBoard(year: 2027, owner: me, in: p)
        let family = BoardStore.createFamily(named: "Sample Family", bringing: mine, in: p)
        let kid = BoardStore.createBoard(year: 2027, owner: me, family: family, forName: "Sample Kid", in: p)
        XCTAssertTrue(kid.isManaged)
        XCTAssertEqual(kid.ownerDisplayName, "Sample Kid")
        XCTAssertNil(kid.avatar)
        XCTAssertEqual(BoardStore.current(in: BoardStore.allBoards(p.context), owner: me), mine, "my card stays my card")
        let next = BoardStore.rollOver(kid, toYear: 2028, carryUnfinished: false, owner: me, in: p)
        XCTAssertEqual(next.forName, "Sample Kid", "next year's card is still theirs")
        XCTAssertEqual(next.family, family)
    }

    func testOneCardInTwoGroups() throws {
        let p = Persistence(inMemory: true)
        let mine = BoardStore.createBoard(year: 2027, owner: me, in: p)
        let family = BoardStore.createFamily(named: "Sample Family", bringing: mine, in: p)
        let work = BoardStore.createFamily(named: "Sample Coworkers", bringing: nil, in: p)
        let copy = BoardStore.addMirror(of: mine, to: work, in: p)
        XCTAssertTrue(copy.isMirror)
        XCTAssertEqual(copy.family, work)
        XCTAssertEqual(mine.family, family, "the original stays where it was")
        XCTAssertEqual(BoardStore.current(in: BoardStore.allBoards(p.context), owner: me), mine, "My Card is the original")

        let goal = BoardStore.goal(at: 5, on: mine, in: p)
        goal.titleText = "Sample goal"
        goal.status = .completed
        BoardStore.addEntry(note: "Did it", to: goal, in: p)
        BoardStore.syncMirrors(of: mine, in: p)
        let mirrored = try XCTUnwrap(copy.squares[5])
        XCTAssertEqual(mirrored.titleText, "Sample goal")
        XCTAssertEqual(mirrored.status, .completed)
        XCTAssertEqual(mirrored.sortedEntries.map(\.noteText), ["Did it"])

        BoardStore.toggleReaction("🎉", on: mirrored, by: other, in: p)
        BoardStore.syncMirrors(of: mine, in: p)
        XCTAssertEqual(mirrored.allReactions.count, 1, "the group's reactions survive a sync")

        BoardStore.delete(mine, in: p.context)
        XCTAssertTrue(BoardStore.mirrors(of: mine, in: p.context).isEmpty || copy.isDeleted, "deleting the card removes its copies")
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
