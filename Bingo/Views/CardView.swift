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
        let photoCounts = Board.squares(from: goals).map { g in (g?.entries ?? []).reduce(0) { $0 + $1.allPhotos.count } }

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HeroBanner(label: "complete",
                           title: isMine ? nil : "\(board.ownerDisplayName)'s card",
                           done: stats.completed, total: stats.total, active: stats.inProgress,
                           lines: stats.lines, blackout: stats.blackout)
                    .overlay(alignment: .topTrailing) {
                        if !isMine {
                            AvatarView(name: board.ownerDisplayName, photo: board.avatar, colorHex: board.avatarColor, size: 38)
                                .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 2))
                                .padding(14)
                        }
                    }
                if board.isMirror && identity.userID == board.ownerID {
                    Label("This is a copy of your card for this group. Edit it on My Card and it updates here.",
                          systemImage: "rectangle.on.rectangle")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                VStack(spacing: 10) {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(0..<BingoRules.squareCount, id: \.self) { i in
                        Button {
                            editing = SquareRef(square: i)
                        } label: {
                            SquareView(state: snap[i], winning: winning.contains(i), oneAway: oneAway.contains(i),
                                       photoCount: photoCounts[i])
                        }
                        .buttonStyle(SquarePressStyle())
                        .disabled(!editable && !snap[i].hasGoal)
                    }
                }
                }
                .padding(12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.border, lineWidth: 1))
                if editable && stats.empty == BingoRules.squareCount {
                    Button {
                        BoardStore.fillWithIdeas(board, in: persistence)
                    } label: {
                        Label("Fill my card with ideas", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(BrandButtonStyle())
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
        .background(Theme.page.ignoresSafeArea())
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
        .onChange(of: snap) { _, _ in
            if editable && !board.isMirror { BoardStore.syncMirrors(of: board, in: persistence) }
        }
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
                } else if board.isArchived {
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

struct CategoryProgressView: View {
    let stats: CardStats

    var body: some View {
        Card(title: "By category", symbol: "chart.bar.fill") {
            VStack(spacing: 12) {
                ForEach(stats.byCategory.values.sorted { $0.info.name < $1.info.name }, id: \.info.id) { p in
                    let cat = p.info
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: cat.symbol)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.white)
                                .frame(width: 22, height: 22)
                                .background(Theme.color(for: cat), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            Text(cat.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Text("\(p.completed)/\(p.total)")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(Theme.inkSoft)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.subtle)
                                Capsule().fill(Theme.color(for: cat).gradient)
                                    .frame(width: max(6, geo.size.width * CGFloat(p.completed) / CGFloat(max(p.total, 1))))
                            }
                        }
                        .frame(height: 7)
                    }
                }
            }
        }
    }
}

struct StartCardView: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity

    var body: some View {
        let year = YearRollover.suggestedYear()
        let thisYear = Calendar.current.component(.year, from: Date())
        ZStack {
            Theme.brand.ignoresSafeArea()
            FloatingBalls()
            VStack(spacing: 18) {
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Color.white.opacity(0.15))
                        .frame(width: 112, height: 112)
                    Image(systemName: "square.grid.3x3.fill")
                        .font(.system(size: 54, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
                Text("Bucket List Bingo")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
                Text("Pick 16 goals for the year. Finish four in a row for a bingo, all sixteen for a blackout.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white.opacity(0.85))
                    .padding(.horizontal, 12)
                Spacer()
                Button {
                    withAnimation(.spring) { _ = BoardStore.createBoard(year: year, owner: identity.owner, in: persistence) }
                } label: {
                    Text("Start my \(String(year)) card")
                        .font(.headline)
                        .foregroundStyle(Theme.purple)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                }
                if year != thisYear {
                    Button("Start a \(String(thisYear)) card instead") {
                        BoardStore.createBoard(year: thisYear, owner: identity.owner, in: persistence)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.9))
                }
            }
            .padding(24)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// The family's rule of "at least N goals in each category", checked off.
struct MinimumsView: View {
    let minimums: [CategoryRules.Shortfall]

    var body: some View {
        let met = minimums.filter(\.met).count
        Card(title: "Category minimums", symbol: "checklist", tint: met == minimums.count ? Theme.green : Theme.amber,
             trailing: "\(met)/\(minimums.count) met") {
            VStack(spacing: 10) {
                ForEach(minimums, id: \.category.id) { m in
                    HStack(spacing: 10) {
                        Image(systemName: m.met ? "checkmark.circle.fill" : "circle.dashed")
                            .font(.system(size: 18))
                            .foregroundStyle(m.met ? Theme.green : Theme.inkSoft)
                        Text(m.category.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(m.have) of \(m.need)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .foregroundStyle(m.met ? Theme.green : Theme.color(for: m.category))
                            .background((m.met ? Theme.green : Theme.color(for: m.category)).opacity(0.12), in: Capsule())
                    }
                }
            }
        }
    }
}

/// Squares press in slightly, like the web app's active:scale.
struct SquarePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.18), value: configuration.isPressed)
    }
}
