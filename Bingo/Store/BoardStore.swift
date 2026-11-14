import Foundation
import SwiftData

/// All writes go through here so views stay simple and the rules live in one place.
enum BoardStore {
    static func allBoards(_ context: ModelContext) -> [Board] {
        let d = FetchDescriptor<Board>(sortBy: [SortDescriptor(\Board.createdAt, order: .reverse)])
        return (try? context.fetch(d)) ?? []
    }

    /// The card shown on the main tab: the newest one that isn't archived.
    static func current(in boards: [Board]) -> Board? {
        boards.filter { !$0.isArchived }.max { ($0.year, $0.createdAt) < ($1.year, $1.createdAt) }
    }

    @discardableResult
    static func createBoard(year: Int, from squares: [SquareState]? = nil, in context: ModelContext) -> Board {
        let board = Board(year: year)
        context.insert(board)
        let seed = squares ?? Array(repeating: SquareState(), count: BingoRules.squareCount)
        for (i, sq) in seed.prefix(BingoRules.squareCount).enumerated() {
            let g = Goal(square: i, title: sq.title, category: sq.category)
            g.statusRaw = sq.status.rawValue
            if sq.status == .completed { g.completedAt = Date() }
            context.insert(g)
            g.board = board
        }
        save(context)
        return board
    }

    static func goal(at square: Int, on board: Board, in context: ModelContext) -> Goal {
        if let g = board.squares[square] { return g }
        let g = Goal(square: square)
        context.insert(g)
        g.board = board
        return g
    }

    static func fillWithIdeas(_ board: Board, in context: ModelContext) {
        var rng = SystemRandomNumberGenerator()
        let before = board.snapshot
        let filled = GoalIdeas.fill(before, using: &rng)
        for (i, sq) in filled.enumerated() where !before[i].hasGoal && sq.hasGoal {
            let g = goal(at: i, on: board, in: context)
            g.title = sq.title
            g.category = sq.category
        }
        save(context)
    }

    static func archive(_ board: Board, in context: ModelContext) {
        board.archivedAt = Date()
        save(context)
    }

    static func unarchive(_ board: Board, in context: ModelContext) {
        board.archivedAt = nil
        save(context)
    }

    /// Archives the card and starts the next one, optionally carrying over
    /// goals that weren't finished.
    @discardableResult
    static func rollOver(_ board: Board, toYear year: Int, carryUnfinished: Bool, in context: ModelContext) -> Board {
        let squares = carryUnfinished ? YearRollover.carryOver(board.snapshot) : nil
        board.archivedAt = Date()
        return createBoard(year: year, from: squares, in: context)
    }

    static func delete(_ board: Board, in context: ModelContext) {
        context.delete(board)
        save(context)
    }

    static func deleteEverything(in context: ModelContext) {
        for b in allBoards(context) { context.delete(b) }
        save(context)
    }

    static func addEntry(note: String, photo: Data?, to goal: Goal, in context: ModelContext) {
        let encoded = photo.flatMap(ImageTools.encode)
        let entry = LogEntry(
            note: Clean.text(note, max: Limits.noteChars, multiline: true),
            photo: encoded?.photo,
            thumbnail: encoded?.thumbnail
        )
        context.insert(entry)
        entry.goal = goal
        goal.updatedAt = Date()
        save(context)
    }

    static func save(_ context: ModelContext) {
        try? context.save()
    }

    // MARK: Backup

    static func exportFile(_ context: ModelContext) throws -> Data {
        let boards = allBoards(context).map { b in
            BackupFile.BoardDTO(
                id: b.id, year: b.year, title: b.title, createdAt: b.createdAt, archivedAt: b.archivedAt,
                goals: b.squares.compactMap { $0 }.filter { !$0.isEmpty }.map { g in
                    BackupFile.GoalDTO(
                        id: g.id, square: g.square, title: g.title, notes: g.notes,
                        category: g.categoryRaw, status: g.statusRaw, updatedAt: g.updatedAt,
                        completedAt: g.completedAt,
                        entries: g.sortedEntries.map { BackupFile.EntryDTO(id: $0.id, note: $0.note, timestamp: $0.timestamp, photo: $0.photo) }
                    )
                }
            )
        }
        return try BackupFile(exportedAt: Date(), boards: boards).encoded()
    }

    /// Adds boards from a backup. Boards already on this device (same id) are
    /// skipped, so importing the same file twice doesn't duplicate anything.
    @discardableResult
    static func importBoards(_ dtos: [BackupFile.BoardDTO], in context: ModelContext) -> Int {
        let existing = Set(allBoards(context).map(\.id))
        var added = 0
        for dto in dtos where !existing.contains(dto.id) {
            let board = Board(year: dto.year, title: dto.title)
            board.id = dto.id
            board.createdAt = dto.createdAt
            board.archivedAt = dto.archivedAt
            context.insert(board)
            for gd in dto.goals {
                let g = Goal(square: gd.square, title: gd.title, category: GoalCategory(rawValue: gd.category) ?? .other)
                g.id = gd.id
                g.notes = gd.notes
                g.statusRaw = gd.status
                g.completedAt = gd.completedAt
                g.updatedAt = gd.updatedAt
                context.insert(g)
                g.board = board
                for ed in gd.entries {
                    let encoded = ed.photo.flatMap(ImageTools.encode)
                    let e = LogEntry(note: ed.note, photo: encoded?.photo, thumbnail: encoded?.thumbnail, timestamp: ed.timestamp)
                    e.id = ed.id
                    context.insert(e)
                    e.goal = g
                }
            }
            added += 1
        }
        save(context)
        return added
    }
}
