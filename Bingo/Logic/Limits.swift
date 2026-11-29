import Foundation

enum Limits {
    static let titleChars = 120
    static let notesChars = 2_000
    static let noteChars = 1_000
    static let boardTitleChars = 60
    static let boards = 500
    static let entriesPerGoal = 300
    static let fileBytes = 400 * 1024 * 1024
    static let photoInputBytes = 40 * 1024 * 1024
    static let photoPixels = 1_600
    static let thumbPixels = 360
    static let years = 1990...2200
    static let photosPerEntry = 6
    static let avatarPixels = 256
    static let categories = 16
    static let categoryNameChars = 30
}

enum Clean {
    /// Trims, drops control characters (keeps newlines where allowed) and caps length.
    static func text(_ s: String, max: Int, multiline: Bool = false) -> String {
        let filtered = s.unicodeScalars.filter { u in
            if multiline && u == "\n" { return true }
            return !CharacterSet.controlCharacters.contains(u)
        }
        let out = String(String.UnicodeScalarView(filtered)).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(out.prefix(max))
    }
}

enum Emoji {
    /// True for exactly one emoji (including flags, skin tones and ZWJ sequences).
    static func isSingle(_ s: String) -> Bool {
        guard s.count == 1, let c = s.first else { return false }
        return c.unicodeScalars.contains { $0.properties.isEmojiPresentation }
            || (c.unicodeScalars.count > 1 && c.unicodeScalars.contains { $0.properties.isEmoji })
    }
}
