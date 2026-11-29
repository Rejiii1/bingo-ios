import Foundation

/// The app's own export format: a JSON file the user saves through the share
/// sheet and can import on any device. Photos travel inside as base64.
struct BackupFile: Codable, Equatable {
    static let currentVersion = 1
    static let formatName = "goal-bingo-backup"

    var format: String = BackupFile.formatName
    var version: Int = BackupFile.currentVersion
    var exportedAt: Date = Date()
    var boards: [BoardDTO] = []

    struct BoardDTO: Codable, Equatable {
        var id: UUID
        var year: Int
        var title: String
        var createdAt: Date
        var archivedAt: Date?
        var goals: [GoalDTO]
    }

    struct GoalDTO: Codable, Equatable {
        var id: UUID
        var square: Int
        var title: String
        var notes: String
        var category: String
        var status: String
        var updatedAt: Date
        var completedAt: Date?
        var entries: [EntryDTO]
    }

    struct EntryDTO: Codable, Equatable {
        var id: UUID
        var note: String
        var timestamp: Date
        var photo: Data?
    }

    enum ImportError: LocalizedError, Equatable {
        case tooLarge, unreadable, wrongFormat, newerVersion

        var errorDescription: String? {
            switch self {
            case .tooLarge: "That file is too large to import."
            case .unreadable: "That file isn't a Bucket List Bingo backup."
            case .wrongFormat: "That file isn't a Bucket List Bingo backup."
            case .newerVersion: "This backup was made by a newer version of the app. Update the app and try again."
            }
        }
    }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    func encoded() throws -> Data { try BackupFile.encoder().encode(self) }

    /// Decodes and cleans a file from outside the app. Photos are still raw here;
    /// the store re-encodes them through ImageTools before saving.
    static func decode(_ data: Data) throws -> BackupFile {
        guard data.count <= Limits.fileBytes else { throw ImportError.tooLarge }
        let file: BackupFile
        do { file = try decoder().decode(BackupFile.self, from: data) } catch { throw ImportError.unreadable }
        guard file.format == formatName else { throw ImportError.wrongFormat }
        guard file.version <= currentVersion else { throw ImportError.newerVersion }
        return file.sanitized()
    }

    /// Built-in category ids pass through, as do family category ids (UUIDs);
    /// anything else becomes "other".
    static func cleanCategoryID(_ raw: String) -> String {
        if GoalCategory(rawValue: raw) != nil || UUID(uuidString: raw) != nil { return raw }
        return GoalCategory.other.rawValue
    }

    func sanitized() -> BackupFile {
        var out = self
        out.boards = boards.prefix(Limits.boards).compactMap { b in
            guard Limits.years.contains(b.year) else { return nil }
            var seen = Set<Int>()
            let goals: [GoalDTO] = b.goals
                .sorted { $0.updatedAt > $1.updatedAt }
                .compactMap { g in
                    guard (0..<BingoRules.squareCount).contains(g.square), seen.insert(g.square).inserted else { return nil }
                    let title = Clean.text(g.title, max: Limits.titleChars)
                    guard !title.isEmpty else { return nil }
                    let status = GoalStatus(rawValue: g.status) ?? .notStarted
                    return GoalDTO(
                        id: g.id,
                        square: g.square,
                        title: title,
                        notes: Clean.text(g.notes, max: Limits.notesChars, multiline: true),
                        category: BackupFile.cleanCategoryID(g.category),
                        status: status.rawValue,
                        updatedAt: g.updatedAt,
                        completedAt: status == .completed ? (g.completedAt ?? g.updatedAt) : nil,
                        entries: g.entries.prefix(Limits.entriesPerGoal).map { e in
                            EntryDTO(
                                id: e.id,
                                note: Clean.text(e.note, max: Limits.noteChars, multiline: true),
                                timestamp: e.timestamp,
                                photo: (e.photo?.count ?? 0) <= Limits.photoInputBytes ? e.photo : nil
                            )
                        }
                    )
                }
                .sorted { $0.square < $1.square }
            return BoardDTO(
                id: b.id,
                year: b.year,
                title: Clean.text(b.title, max: Limits.boardTitleChars),
                createdAt: b.createdAt,
                archivedAt: b.archivedAt,
                goals: goals
            )
        }
        return out
    }
}
