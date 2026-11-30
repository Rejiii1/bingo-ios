import CoreData
import SwiftUI
import UIKit

/// Sample family used for App Store screenshots and design review. Runs only
/// when the app is launched with `-demo`, into an in-memory store. All names
/// and content are made up.
enum DemoData {
    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    /// Sets the identity before anything reads it.
    static func prepareDefaults() {
        guard isOn else { return }
        let d = UserDefaults.standard
        d.set("demo-me", forKey: "identity.userID")
        d.set("Alex", forKey: "identity.displayName")
        d.set("#8B5CF6", forKey: "identity.avatarColor")
        d.set(true, forKey: OnboardingView.doneKey)
    }

    static func seed(_ p: Persistence) {
        guard isOn, BoardStore.allBoards(p.context).isEmpty else { return }
        let me = Owner(id: "demo-me", name: "Alex", color: "#8B5CF6")
        let jordan = Owner(id: "demo-jordan", name: "Jordan", avatar: avatar(Theme.blue, "J"), color: "")
        let year = YearRollover.suggestedYear()

        let mine = BoardStore.createBoard(year: year, owner: me, in: p)
        let family = BoardStore.createFamily(named: "The Rivera Family", bringing: mine, in: p)
        fill(mine, [
            ("Run a 5K", .health, .completed), ("Visit a national park", .adventure, .completed),
            ("Read 12 books", .learning, .inProgress), ("Host a game night", .family, .completed),
            ("Plant a garden", .home, .inProgress), ("Bake bread from scratch", .creative, .completed),
            ("Try paddleboarding", .adventure, .notStarted), ("Declutter the garage", .home, .notStarted),
            ("Go camping overnight", .adventure, .completed), ("Learn a song on guitar", .creative, .inProgress),
            ("Take a cooking class", .learning, .completed), ("Call Grandma weekly", .family, .completed),
            ("Build an emergency fund", .money, .inProgress), ("Watch a sunrise", .adventure, .completed),
            ("Visit a new museum", .learning, .failed), ("Make a photo book", .creative, .completed),
        ], in: p)

        let theirs = BoardStore.createBoard(year: year, owner: jordan, family: family, in: p)
        fill(theirs, [
            ("Half marathon", .health, .completed), ("Learn Spanish basics", .learning, .inProgress),
            ("Weekend road trip", .adventure, .completed), ("Fix the fence", .home, .completed),
            ("Date night monthly", .family, .inProgress), ("Paint a canvas", .creative, .notStarted),
            ("Track spending", .money, .completed), ("Try rock climbing", .adventure, .notStarted),
            ("Volunteer together", .family, .completed), ("Read 6 books", .learning, .inProgress),
            ("Start composting", .home, .notStarted), ("Go stargazing", .adventure, .completed),
        ], in: p)

        let kid = BoardStore.createBoard(year: year, owner: me, family: family, forName: "Riley", in: p)
        fill(kid, [
            ("Learn to ride a bike", .health, .completed), ("Read 20 books", .learning, .inProgress),
            ("Build a fort", .creative, .completed), ("Swim without floaties", .health, .inProgress),
            ("Plant sunflowers", .home, .completed), ("Visit the zoo", .adventure, .completed),
            ("Make a new friend", .family, .completed), ("Learn to tie shoes", .learning, .notStarted),
        ], in: p)

        let photoColors: [(UIColor, String)] = [(.systemTeal, "mountain.2.fill"), (.systemOrange, "sun.max.fill"),
                                                (.systemGreen, "leaf.fill"), (.systemPink, "heart.fill"),
                                                (.systemIndigo, "tent.fill"), (.systemYellow, "star.fill")]
        let notes = ["Made it to the top!", "Finally done 🎉", "Halfway there", "Best day of the summer",
                     "So proud of this one", "Rain didn't stop us"]
        var i = 0
        for board in [mine, theirs, kid] {
            for goal in board.squares.compactMap({ $0 }).filter({ !$0.isEmpty }).prefix(3) {
                let (color, symbol) = photoColors[i % photoColors.count]
                BoardStore.addEntry(note: notes[i % notes.count], photos: [photo(color, symbol)], to: goal, in: p)
                BoardStore.toggleReaction(["🎉", "❤️", "🔥"][i % 3], on: goal, by: i % 2 == 0 ? jordan : me, in: p)
                i += 1
            }
        }
    }

    private static func fill(_ board: Board, _ goals: [(String, GoalCategory, GoalStatus)], in p: Persistence) {
        for (i, g) in goals.enumerated() where i < BingoRules.squareCount {
            let goal = BoardStore.goal(at: i, on: board, in: p)
            goal.titleText = g.0
            goal.categoryID = g.1.rawValue
            goal.status = g.2
        }
        BoardStore.save(p.context)
    }

    private static func photo(_ color: UIColor, _ symbol: String) -> Data {
        let size = CGSize(width: 800, height: 800)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [color.cgColor, color.withAlphaComponent(0.55).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            let config = UIImage.SymbolConfiguration(pointSize: 260, weight: .bold)
            if let sym = UIImage(systemName: symbol, withConfiguration: config)?.withTintColor(.white.withAlphaComponent(0.9), renderingMode: .alwaysOriginal) {
                sym.draw(at: CGPoint(x: (size.width - sym.size.width) / 2, y: (size.height - sym.size.height) / 2))
            }
        }
        return image.jpegData(compressionQuality: 0.85) ?? Data()
    }

    private static func avatar(_ color: Color, _ letter: String) -> Data? {
        ImageTools.avatar(photo(UIColor(color), "person.fill"))
    }
}
