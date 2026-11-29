import Foundation

/// The small slice of the current card that widgets show. The app writes it to
/// the shared App Group container; the widget extension only ever reads it.
struct WidgetSnapshot: Codable, Equatable {
    var title: String
    var year: Int
    var squares: [SquareState]

    static let fileName = "widget-snapshot.json"
    static let widgetKinds = ["CardWidget", "ProgressWidget"]

    var stats: CardStats { Stats.card(squares) }

    /// Goals that would complete a line, for "next up" hints.
    var oneAwayTitles: [String] {
        BingoRules.oneAway(squares).sorted().map { squares[$0].title }
    }

    static var directory: URL? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String,
              !id.isEmpty, !id.contains("$(") else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }

    static func load(from dir: URL? = directory) -> WidgetSnapshot? {
        guard let url = dir?.appendingPathComponent(fileName),
              let data = try? Data(contentsOf: url),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
              snap.squares.count == BingoRules.squareCount else { return nil }
        return snap
    }

    /// Returns true if the file changed.
    @discardableResult
    static func store(_ snap: WidgetSnapshot?, in dir: URL? = directory) -> Bool {
        guard let url = dir?.appendingPathComponent(fileName) else { return false }
        if load(from: dir) == snap { return false }
        guard let snap else {
            try? FileManager.default.removeItem(at: url)
            return true
        }
        guard let data = try? JSONEncoder().encode(snap) else { return false }
        return (try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }

    private static let sampleRows: [(String, GoalStatus, GoalCategory)] = [
            ("Run a 5K", .completed, .health),
            ("Visit a national park", .completed, .adventure),
            ("Read 12 books", .inProgress, .learning),
            ("Host a game night", .completed, .family),
            ("Plant a garden", .notStarted, .home),
            ("Bake bread", .completed, .creative),
            ("Try a new sport", .inProgress, .health),
            ("Declutter a room", .notStarted, .home),
            ("Go camping", .notStarted, .adventure),
            ("Learn a song", .inProgress, .creative),
            ("Take an online course", .completed, .learning),
            ("Call an old friend", .completed, .family),
            ("Track spending", .notStarted, .money),
            ("Watch a sunrise", .notStarted, .adventure),
            ("Visit a museum", .notStarted, .learning),
            ("Make a photo book", .completed, .creative),
    ]

    static let sample = WidgetSnapshot(
        title: "2027 Bingo",
        year: 2027,
        squares: sampleRows.map { SquareState(title: $0.0, status: $0.1, category: .builtIn($0.2)) }
    )
}
