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
