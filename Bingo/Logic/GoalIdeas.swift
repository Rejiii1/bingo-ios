import Foundation

/// Built-in suggestions so a new card can be filled in a couple of minutes.
enum GoalIdeas {
    struct Idea: Hashable, Identifiable {
        var title: String
        var category: GoalCategory
        var id: String { "\(category.rawValue):\(title)" }
    }

    private static let groups: [(GoalCategory, [String])] = [
        (.adventure, [
            "Visit a national park", "Go camping overnight", "Try kayaking or paddleboarding",
            "Watch a sunrise somewhere new", "Take a weekend road trip", "Hike a trail over 5 miles",
            "Visit a state you've never been to", "Go stargazing away from city lights",
        ]),
        (.health, [
            "Run a 5K", "Drink water every day for a month", "Try a new sport",
            "Do 30 days of stretching", "Go to bed by 10:30 for two weeks", "Walk 10,000 steps a day for a month",
            "Cook a new healthy recipe every week for a month", "Take a full week off screens after 9pm",
        ]),
        (.family, [
            "Host a game night", "Write a letter to a grandparent", "Plan a surprise for someone",
            "Have a no-phones dinner every week for a month", "Take a family photo", "Call an old friend",
            "Teach someone a skill you have", "Volunteer together",
        ]),
        (.learning, [
            "Read 12 books", "Learn 100 words in a new language", "Take an online course",
            "Learn to cook a dish from another country", "Visit a museum", "Learn a card trick",
            "Watch a documentary each month", "Learn basic first aid",
        ]),
        (.home, [
            "Declutter one room", "Plant a garden", "Fix that thing you keep putting off",
            "Organize the photos from last year", "Repaint a room", "Start composting",
            "Make a home emergency kit", "Grow a plant from seed",
        ]),
        (.creative, [
            "Paint or draw something to frame", "Write a short story", "Learn a song on an instrument",
            "Make a photo book", "Build something with wood", "Bake bread from scratch",
            "Start a journal and keep it for a month", "Make a short video",
        ]),
        (.money, [
            "Build a small emergency fund", "Track spending for a month", "Have a no-spend weekend",
            "Sell things you don't use", "Cancel unused subscriptions", "Learn how your retirement account works",
        ]),
    ]

    static let all: [Idea] = groups.flatMap { group in group.1.map { Idea(title: $0, category: group.0) } }

    static func ideas(in category: GoalCategory) -> [Idea] { all.filter { $0.category == category } }

    /// Fills the empty squares of a card with random ideas not already on it.
    static func fill<R: RandomNumberGenerator>(_ squares: [SquareState], using rng: inout R) -> [SquareState] {
        let used = Set(squares.map { $0.title.lowercased() })
        var pool = all.filter { !used.contains($0.title.lowercased()) }.shuffled(using: &rng)
        return squares.map { sq in
            guard !sq.hasGoal, let idea = pool.popLast() else { return sq }
            return SquareState(title: idea.title, status: .notStarted, category: .builtIn(idea.category))
        }
    }
}
