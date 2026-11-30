import CoreData
import StoreKit
import SwiftUI

struct CardTab: View {
    @EnvironmentObject private var identity: Identity
    @FetchRequest(fetchRequest: CardTab.request) private var boards: FetchedResults<Board>

    static var request: NSFetchRequest<Board> {
        let r = NSFetchRequest<Board>(entityName: "Board")
        r.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
        return r
    }

    var body: some View {
        let current = BoardStore.current(in: Array(boards), owner: identity.owner)
        NavigationStack {
            if let board = current {
                CardView(board: board, editable: true, feedsWidget: true)
                    .id(board.objectID)
            } else {
                StartCardView()
            }
        }
        .onChange(of: current?.objectID, initial: true) { _, id in
            if id == nil { WidgetSync.update(nil) }
        }
    }
}

private struct SquareRef: Identifiable {
    let square: Int
    var id: Int { square }
}

struct CardView: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var identity: Identity
    @ObservedObject var board: Board
    let editable: Bool
    let feedsWidget: Bool
    @FetchRequest private var goals: FetchedResults<Goal>

    @State private var editing: SquareRef?
    @State private var celebration: BingoRules.Event = .none
    @Environment(\.requestReview) private var requestReview
    @State private var sharing = false
    @State private var confirmRollover = false
    @State private var confirmDelete = false
    @State private var renaming = false
    @State private var renameText = ""

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: BingoRules.size)

    init(board: Board, editable: Bool, feedsWidget: Bool = false) {
        self.board = board
        self.editable = editable
        self.feedsWidget = feedsWidget
        let r = NSFetchRequest<Goal>(entityName: "Goal")
        r.predicate = NSPredicate(format: "board == %@", board)
        r.sortDescriptors = [NSSortDescriptor(key: "square", ascending: true)]
        _goals = FetchRequest(fetchRequest: r)
    }

    var body: some View {
        let snap = board.snapshot(using: goals)
        let stats = Stats.card(snap)
        let winning = BingoRules.winningSquares(snap)
        let oneAway: Set<Int> = editable ? BingoRules.oneAway(snap) : []
        let isMine = identity.isMine(board)

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !isMine {
                    HStack(spacing: 8) {
                        board.ownerAvatar
                        Text("\(board.ownerDisplayName)'s card")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                StatsHeader(stats: stats)
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(0..<BingoRules.squareCount, id: \.self) { i in
                        Button {
                            editing = SquareRef(square: i)
                        } label: {
                            SquareView(state: snap[i], winning: winning.contains(i), oneAway: oneAway.contains(i))
                        }
                        .buttonStyle(.plain)
                        .disabled(!editable && !snap[i].hasGoal)
                    }
                }
                if editable && stats.empty == BingoRules.squareCount {
                    Button {
                        BoardStore.fillWithIdeas(board, in: persistence)
                    } label: {
                        Label("Fill my card with ideas", systemImage: "wand.and.stars")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Text("Or tap any square to write your own goal.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                let minimums = CategoryRules.minimums(snap, categories: board.categoryInfos)
                if !minimums.isEmpty { MinimumsView(minimums: minimums) }
                if stats.total > 0 { CategoryProgressView(stats: stats) }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(board.displayTitle)
        .toolbar { toolbar(stats: stats, isMine: isMine) }
        .sheet(item: $editing) { ref in
            GoalEditorView(board: board, square: ref.square, editable: editable)
        }
        .sheet(isPresented: $sharing) { ShareCardSheet(title: board.displayTitle, squares: snap) }
        .confirmationDialog("Start your \(String(board.year + 1)) card?", isPresented: $confirmRollover, titleVisibility: .visible) {
            Button("Carry over unfinished goals") {
                BoardStore.rollOver(board, toYear: board.yearValue + 1, carryUnfinished: true, owner: identity.owner, in: persistence)
            }
            Button("Start with a blank card") {
                BoardStore.rollOver(board, toYear: board.yearValue + 1, carryUnfinished: false, owner: identity.owner, in: persistence)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This card moves to the Archive, where you can still look back at it.")
        }
        .confirmationDialog("Delete this card?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete card and photos", role: .destructive) {
                BoardStore.delete(board, in: persistence.context)
                dismiss()
            }
        } message: {
            Text("This removes it from every device signed in to your iCloud, and from your family. It can't be undone.")
        }
        .alert("Name this card", isPresented: $renaming) {
            TextField("\(String(board.year)) Bingo", text: $renameText)
            Button("Save") {
                board.title = Clean.text(renameText, max: Limits.boardTitleChars)
                BoardStore.save(persistence.context)
            }
            Button("Cancel", role: .cancel) {}
        }
        .overlay {
            if celebration != .none {
                CelebrationView(event: celebration) {
                    withAnimation { celebration = .none }
                    askForRatingOnce()
                }
            }
        }
        .sensoryFeedback(.success, trigger: celebration) { _, new in new != .none }
        .onChange(of: snap) { old, new in
            guard editable else { return }
            let event = BingoRules.event(from: old, to: new)
            if event != .none { celebration = event }
        }
        .onChange(of: WidgetSnapshot(title: board.displayTitle, year: board.yearValue, squares: snap), initial: true) { _, widget in
            if feedsWidget { WidgetSync.update(widget) }
        }
    }

    /// Apple's rating prompt, at most once per app version and only right after
    /// a bingo, when people are happiest. iOS also limits how often it shows.
    private func askForRatingOnce() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let key = "review.askedVersion"
        guard UserDefaults.standard.string(forKey: key) != version else { return }
        UserDefaults.standard.set(version, forKey: key)
        Task {
            try? await Task.sleep(for: .seconds(1))
            requestReview()
        }
    }

    @ToolbarContentBuilder
    private func toolbar(stats: CardStats, isMine: Bool) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button { sharing = true } label: { Label("Share card image", systemImage: "square.and.arrow.up") }
                if editable {
                    if stats.empty > 0 {
                        Button { BoardStore.fillWithIdeas(board, in: persistence) } label: {
                            Label("Fill empty squares with ideas", systemImage: "wand.and.stars")
                        }
                    }
                    Button {
                        renameText = board.title ?? ""
                        renaming = true
                    } label: { Label("Rename card", systemImage: "pencil") }
                    Divider()
                    Button { confirmRollover = true } label: {
                        Label("Start \(String(board.year + 1)) card", systemImage: "arrow.forward.circle")
                    }
                    Button { BoardStore.archive(board, in: persistence.context) } label: {
                        Label("Archive this card", systemImage: "archivebox")
                    }
                } else if isMine {
                    Button {
                        BoardStore.unarchive(board, in: persistence.context)
                        dismiss()
                    } label: { Label("Move back to My Card", systemImage: "arrow.uturn.backward") }
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete card", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("Card options")
        }
    }
}

struct StatsHeader: View {
    let stats: CardStats

    var body: some View {
        HStack(spacing: 12) {
            stat("\(stats.completed)/\(stats.total)", "done")
            stat("\(stats.completionRate)%", "complete")
            stat(stats.blackout ? "ALL" : "\(stats.lines)", stats.lines == 1 ? "bingo" : "bingos", highlight: stats.lines > 0)
        }
    }

    private func stat(_ value: String, _ label: String, highlight: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title2.weight(.heavy).monospacedDigit())
                .fontDesign(.rounded)
                .foregroundStyle(highlight ? Theme.amber : .primary)
            Text(label.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct CategoryProgressView: View {
    let stats: CardStats

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("By category").font(.headline)
            ForEach(stats.byCategory.values.sorted { $0.info.name < $1.info.name }, id: \.info.id) { p in
                let cat = p.info
                Group {
                    HStack {
                        Label(cat.name, systemImage: cat.symbol)
                            .font(.subheadline)
                            .foregroundStyle(Theme.color(for: cat))
                        Spacer()
                        Text("\(p.completed)/\(p.total)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: Double(p.completed), total: Double(max(p.total, 1)))
                        .tint(Theme.color(for: cat))
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct StartCardView: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity

    var body: some View {
        let year = YearRollover.suggestedYear()
        let thisYear = Calendar.current.component(.year, from: Date())
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 64))
                .foregroundStyle(Theme.purple.gradient)
            Text("Make this year a game")
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text("Pick 16 goals for the year. Finish four in a row for a bingo. Finish them all for a blackout.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                BoardStore.createBoard(year: year, owner: identity.owner, in: persistence)
            } label: {
                Text("Start my \(String(year)) card").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            if year != thisYear {
                Button("Start a \(String(thisYear)) card instead") {
                    BoardStore.createBoard(year: thisYear, owner: identity.owner, in: persistence)
                }
            }
        }
        .padding(24)
        .navigationTitle("Bucket List Bingo")
    }
}

/// The family's rule of "at least N goals in each category", checked off.
struct MinimumsView: View {
    let minimums: [CategoryRules.Shortfall]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Category minimums").font(.headline)
                Spacer()
                let met = minimums.filter(\.met).count
                Text("\(met)/\(minimums.count) met")
                    .font(.subheadline)
                    .foregroundStyle(met == minimums.count ? Theme.green : .secondary)
            }
            ForEach(minimums, id: \.category.id) { m in
                HStack {
                    Image(systemName: m.met ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(m.met ? Theme.green : .secondary)
                    Label(m.category.name, systemImage: m.category.symbol)
                        .foregroundStyle(Theme.color(for: m.category))
                    Spacer()
                    Text("\(m.have) of \(m.need)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
