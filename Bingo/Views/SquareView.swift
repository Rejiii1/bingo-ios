import SwiftUI

struct SquareView: View {
    let state: SquareState
    var winning = false
    var oneAway = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack {
            shape.fill(Theme.fill(for: state.status, hasGoal: state.hasGoal))
            shape.strokeBorder(
                border,
                style: StrokeStyle(lineWidth: winning ? 2.5 : 1.2, dash: state.hasGoal ? [] : [5, 4])
            )
            if state.hasGoal {
                VStack(alignment: .leading, spacing: 3) {
                    Image(systemName: state.category.symbol)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.color(for: state.category))
                    Text(state.title)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(4)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(.primary)
                        .strikethrough(state.status == .failed, color: .secondary)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(6)
            } else {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay(alignment: .bottomTrailing) {
            if state.hasGoal && state.status != .notStarted {
                Image(systemName: state.status.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.color(for: state.status))
                    .padding(5)
            }
        }
        .overlay(alignment: .topTrailing) {
            if winning {
                Image(systemName: "star.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.amber)
                    .padding(5)
            } else if oneAway {
                Circle().fill(Theme.amber).frame(width: 7, height: 7).padding(6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var border: Color {
        if winning { return Theme.amber }
        guard state.hasGoal else { return Color.secondary.opacity(0.35) }
        switch state.status {
        case .completed: return Theme.green.opacity(0.6)
        case .inProgress: return Theme.blue.opacity(0.45)
        case .failed: return Theme.red.opacity(0.35)
        case .notStarted: return Color.secondary.opacity(0.25)
        }
    }

    private var accessibilityText: String {
        guard state.hasGoal else { return "Empty square. Add a goal." }
        var parts = [state.title, state.status.label]
        if winning { parts.append("part of a bingo") } else if oneAway { parts.append("one away from a bingo") }
        return parts.joined(separator: ", ")
    }
}
