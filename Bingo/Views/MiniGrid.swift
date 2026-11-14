import SwiftUI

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
