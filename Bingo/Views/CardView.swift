import SwiftData
import SwiftUI

struct CardTab: View {
    @Query(sort: \Board.createdAt, order: .reverse) private var boards: [Board]

    var body: some View {
        let current = BoardStore.current(in: boards)
        NavigationStack {
            if let board = current {
                CardView(board: board, editable: true)
                    .id(board.id)
            } else {
                StartCardView()
            }
        }
        .onChange(of: current.map(WidgetSnapshot.init(board:)), initial: true) { _, snap in
            WidgetSync.update(snap)
        }
    }
}

private struct SquareRef: Identifiable {
    let square: Int
    var id: Int { square }
}

struct CardView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let board: Board
    let editable: Bool

    @State private var editing: SquareRef?
    @State private var celebration: BingoRules.Event = .none
    @State private var sharing = false
    @State private var confirmRollover = false
    @State private var confirmDelete = false
    @State private var renaming = false
    @State private var renameText = ""

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: BingoRules.size)

    var body: some View {
        let snap = board.snapshot
        let stats = Stats.card(snap)
        let winning = BingoRules.winningSquares(snap)
        let oneAway: Set<Int> = editable ? BingoRules.oneAway(snap) : []

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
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
                        BoardStore.fillWithIdeas(board, in: context)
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
                if stats.total > 0 { CategoryProgressView(stats: stats) }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(board.displayTitle)
        .toolbar { toolbar(stats: stats) }
        .sheet(item: $editing) { ref in
            GoalEditorView(board: board, square: ref.square, editable: editable)
        }
        .sheet(isPresented: $sharing) { ShareCardSheet(board: board) }
        .confirmationDialog("Start your \(String(board.year + 1)) card?", isPresented: $confirmRollover, titleVisibility: .visible) {
            Button("Carry over unfinished goals") {
                BoardStore.rollOver(board, toYear: board.year + 1, carryUnfinished: true, in: context)
            }
            Button("Start with a blank card") {
                BoardStore.rollOver(board, toYear: board.year + 1, carryUnfinished: false, in: context)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This card moves to the Archive, where you can still look back at it.")
        }
        .confirmationDialog("Delete this card?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete card and photos", role: .destructive) {
                BoardStore.delete(board, in: context)
                dismiss()
            }
        } message: {
            Text("This removes it from every device signed in to your iCloud. It can't be undone.")
        }
        .alert("Name this card", isPresented: $renaming) {
            TextField("\(String(board.year)) Bingo", text: $renameText)
            Button("Save") {
                board.title = Clean.text(renameText, max: Limits.boardTitleChars)
                BoardStore.save(context)
            }
            Button("Cancel", role: .cancel) {}
        }
        .overlay {
            if celebration != .none {
                CelebrationView(event: celebration) { withAnimation { celebration = .none } }
            }
        }
        .sensoryFeedback(.success, trigger: celebration) { _, new in new != .none }
        .onChange(of: snap) { old, new in
            guard editable else { return }
            let event = BingoRules.event(from: old, to: new)
            if event != .none { celebration = event }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(stats: CardStats) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button { sharing = true } label: { Label("Share card image", systemImage: "square.and.arrow.up") }
                if editable {
                    if stats.empty > 0 {
                        Button { BoardStore.fillWithIdeas(board, in: context) } label: {
                            Label("Fill empty squares with ideas", systemImage: "wand.and.stars")
                        }
                    }
                    Button {
                        renameText = board.title
                        renaming = true
                    } label: { Label("Rename card", systemImage: "pencil") }
                    Divider()
                    Button { confirmRollover = true } label: {
                        Label("Start \(String(board.year + 1)) card", systemImage: "arrow.forward.circle")
                    }
                    Button { BoardStore.archive(board, in: context) } label: {
                        Label("Archive this card", systemImage: "archivebox")
                    }
                } else {
                    Button {
                        BoardStore.unarchive(board, in: context)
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
            stat("\(stats.completed)/\(max(stats.total, 0))", "done")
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
            ForEach(GoalCategory.allCases) { cat in
                if let p = stats.byCategory[cat] {
                    HStack {
                        Label(cat.label, systemImage: cat.symbol)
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
    @Environment(\.modelContext) private var context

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
                BoardStore.createBoard(year: year, in: context)
            } label: {
                Text("Start my \(String(year)) card").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            if year != thisYear {
                Button("Start a \(String(thisYear)) card instead") {
                    BoardStore.createBoard(year: thisYear, in: context)
                }
            }
            Text("Moving from the web version? Import it in Settings.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .navigationTitle("Goal Bingo")
    }
}
