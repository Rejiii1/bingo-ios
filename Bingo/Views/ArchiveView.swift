import SwiftData
import SwiftUI

struct ArchiveView: View {
    @Query(sort: \Board.year, order: .reverse) private var boards: [Board]

    var body: some View {
        let archived = boards.filter(\.isArchived)
        NavigationStack {
            Group {
                if archived.isEmpty {
                    ContentUnavailableView(
                        "No past cards yet",
                        systemImage: "archivebox",
                        description: Text("When you start a new card, the old one lands here.")
                    )
                } else {
                    List(archived) { board in
                        NavigationLink {
                            CardView(board: board, editable: false)
                        } label: {
                            ArchiveRow(board: board)
                        }
                    }
                }
            }
            .navigationTitle("Archive")
        }
    }
}

private struct ArchiveRow: View {
    let board: Board

    var body: some View {
        let stats = Stats.card(board.snapshot)
        HStack(spacing: 14) {
            MiniGrid(squares: board.snapshot)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(board.displayTitle).font(.headline)
                Text("\(stats.completed) of \(stats.total) done · \(stats.lines) \(stats.lines == 1 ? "bingo" : "bingos")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct MiniGrid: View {
    let squares: [SquareState]

    var body: some View {
        let winning = BingoRules.winningSquares(squares)
        Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            ForEach(0..<BingoRules.size, id: \.self) { r in
                GridRow {
                    ForEach(0..<BingoRules.size, id: \.self) { c in
                        let i = r * BingoRules.size + c
                        RoundedRectangle(cornerRadius: 2)
                            .fill(color(i, winning: winning))
                    }
                }
            }
        }
    }

    private func color(_ i: Int, winning: Set<Int>) -> Color {
        guard i < squares.count, squares[i].hasGoal else { return Color.secondary.opacity(0.15) }
        if winning.contains(i) { return Theme.amber }
        return squares[i].isDone ? Theme.green : Color.secondary.opacity(0.35)
    }
}
