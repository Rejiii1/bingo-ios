import Foundation

/// Reads the JSON the self-hosted web version returns from its data endpoint
/// (`familyMembers[].grid[]` plus `globalCategories`), so someone moving from the
/// web version keeps their card. Photos there are server URLs, so only goals,
/// statuses, notes and progress notes come across.
enum LegacyImport {
    struct Member: Equatable, Identifiable {
        var id: String
        var name: String
        var board: BackupFile.BoardDTO
    }

    enum Failure: LocalizedError, Equatable {
        case unreadable, noMembers

        var errorDescription: String? {
            switch self {
            case .unreadable: "That file doesn't look like an export from the web version."
            case .noMembers: "No cards were found in that file."
            }
        }
    }

    static func members(from data: Data, year: Int) throws -> [Member] {
        guard data.count <= Limits.fileBytes,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let people = root["familyMembers"] as? [[String: Any]] else { throw Failure.unreadable }

        var categoryNames: [String: String] = [:]
        for c in root["globalCategories"] as? [[String: Any]] ?? [] {
            if let id = string(c["id"]), let name = c["name"] as? String { categoryNames[id] = name }
        }

        let out: [Member] = people.compactMap { p in
            let id = string(p["id"]) ?? UUID().uuidString
            let name = Clean.text(p["name"] as? String ?? "", max: 60)
            let grid = p["grid"] as? [[String: Any]] ?? []
            let goals: [BackupFile.GoalDTO] = grid.prefix(BingoRules.squareCount).enumerated().compactMap { index, sq in
                let title = sq["title"] as? String ?? ""
                guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                let status = GoalStatus(rawValue: sq["status"] as? String ?? "") ?? .notStarted
                let updated = date(sq["lastUpdated"]) ?? Date()
                let catName = string(sq["category"]).flatMap { categoryNames[$0] } ?? ""
                let entries: [BackupFile.EntryDTO] = (sq["completions"] as? [[String: Any]] ?? []).compactMap { c in
                    let note = c["note"] as? String ?? ""
                    guard !note.isEmpty else { return nil }
                    return BackupFile.EntryDTO(id: UUID(), note: note, timestamp: date(c["timestamp"]) ?? updated, photo: nil)
                }
                return BackupFile.GoalDTO(
                    id: UUID(),
                    square: index,
                    title: title,
                    notes: sq["notes"] as? String ?? "",
                    category: category(named: catName).rawValue,
                    status: status.rawValue,
                    updatedAt: updated,
                    completedAt: status == .completed ? updated : nil,
                    entries: entries
                )
            }
            guard !goals.isEmpty else { return nil }
            let board = BackupFile.BoardDTO(id: UUID(), year: year, title: "", createdAt: Date(), archivedAt: nil, goals: goals)
            let clean = BackupFile(boards: [board]).sanitized().boards.first ?? board
            return Member(id: id, name: name.isEmpty ? "Card" : name, board: clean)
        }
        guard !out.isEmpty else { throw Failure.noMembers }
        return out
    }

    /// Best guess from a free-text category name to the app's fixed categories.
    static func category(named raw: String) -> GoalCategory {
        let s = raw.lowercased()
        let table: [(GoalCategory, [String])] = [
            (.health, ["health", "fitness", "exercise", "wellness", "body", "run", "sport"]),
            (.adventure, ["adventure", "travel", "trip", "outdoor", "explore"]),
            (.family, ["family", "friend", "social", "relationship", "kids", "couple"]),
            (.learning, ["learn", "skill", "read", "book", "school", "education", "career"]),
            (.home, ["home", "house", "garden", "yard", "diy"]),
            (.creative, ["creative", "art", "music", "craft", "write", "hobby"]),
            (.money, ["money", "finance", "saving", "budget"]),
        ]
        for (cat, words) in table where words.contains(where: { s.contains($0) }) { return cat }
        return .other
    }

    private static func string(_ v: Any?) -> String? {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return nil
    }

    static func date(_ v: Any?) -> Date? {
        if let n = v as? NSNumber {
            let x = n.doubleValue
            return Date(timeIntervalSince1970: x > 10_000_000_000 ? x / 1000 : x)
        }
        guard let s = v as? String, !s.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: s) { return d }
        let sql = DateFormatter()
        sql.locale = Locale(identifier: "en_US_POSIX")
        sql.timeZone = TimeZone(identifier: "UTC")
        sql.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return sql.date(from: s)
    }
}
