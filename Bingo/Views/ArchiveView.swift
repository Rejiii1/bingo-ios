import CoreData
import SwiftUI

struct ArchiveView: View {
    @EnvironmentObject private var identity: Identity
    @FetchRequest(fetchRequest: ArchiveView.request) private var boards: FetchedResults<Board>

    static var request: NSFetchRequest<Board> {
        let r = NSFetchRequest<Board>(entityName: "Board")
        r.predicate = NSPredicate(format: "archivedAt != nil")
        r.sortDescriptors = [NSSortDescriptor(key: "year", ascending: false), NSSortDescriptor(key: "createdAt", ascending: false)]
        return r
    }

    var body: some View {
        let archived = boards.filter { identity.isMine($0) }
        NavigationStack {
            Group {
                if archived.isEmpty {
                    ContentUnavailableView(
                        "No past cards yet",
                        systemImage: "archivebox",
                        description: Text("When you start a new card, the old one lands here.")
                    )
                } else {
                    List(archived, id: \.objectID) { board in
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
    @ObservedObject var board: Board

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
