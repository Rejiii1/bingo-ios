import SwiftUI

/// One bingo square, styled like the web app: pastel status gradient, a
/// category color bar along the top, the category name in small caps, and a
/// round status badge. Winning squares glow green with a star.
struct SquareView: View {
    let state: SquareState
    var winning = false
    var oneAway = false
    var photoCount = 0
    var compact = false

    @State private var pulse = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 9 : 14, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(Theme.squareFill(for: state.status, hasGoal: state.hasGoal))

            if state.hasGoal {
                Capsule()
                    .fill(winning ? Theme.amber : Theme.color(for: state.category))
                    .frame(height: compact ? 2 : 3)
                    .padding(.horizontal, compact ? 6 : 10)

                VStack(alignment: .leading, spacing: compact ? 1 : 3) {
                    Text(state.category.name.uppercased())
                        .font(.system(size: compact ? 6 : 8.5, weight: .bold))
                        .tracking(0.4)
                        .foregroundStyle(Theme.color(for: state.category))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(state.title)
                        .font(.system(size: compact ? 8 : 12, weight: .medium))
                        .foregroundStyle(Theme.squareText(for: state.status))
                        .strikethrough(state.status == .failed)
                        .lineLimit(compact ? 3 : 4)
                        .minimumScaleFactor(0.6)
                        .allowsTightening(true)
                        .fixedSize(horizontal: false, vertical: false)
                    Spacer(minLength: 0)
                    HStack(spacing: 2) {
                        if photoCount > 0 && !compact {
                            Image(systemName: "photo")
                                .font(.system(size: 8))
                            Text("\(photoCount)")
                                .font(.system(size: 8.5, weight: .medium))
                        }
                        Spacer(minLength: 0)
                        StatusBadge(status: state.status, size: compact ? 12 : 19)
                            .opacity(pulse && state.status == .inProgress ? 0.6 : 1)
                    }
                    .foregroundStyle(Theme.inkSoft)
                }
                .padding(.horizontal, compact ? 5 : 8)
                .padding(.top, compact ? 5 : 9)
                .padding(.bottom, compact ? 4 : 7)
            } else {
                Image(systemName: "plus")
                    .font(.system(size: compact ? 10 : 18, weight: .medium))
                    .foregroundStyle(Color(light: 0xD1D5DB, dark: 0x475569))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if winning {
                Image(systemName: "star.fill")
                    .font(.system(size: compact ? 7 : 11))
                    .foregroundStyle(Theme.gold)
                    .shadow(color: Theme.amber.opacity(0.5), radius: 2)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(compact ? 3 : 5)
            } else if oneAway {
                Circle()
                    .fill(Theme.amber)
                    .frame(width: 7, height: 7)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(7)
            }
        }
        .overlay {
            shape.strokeBorder(
                winning ? Theme.green : Theme.squareBorder(for: state.status, hasGoal: state.hasGoal),
                style: StrokeStyle(lineWidth: winning ? 2 : 1.5, dash: state.hasGoal ? [] : [5, 4])
            )
        }
        .shadow(color: winning ? Theme.green.opacity(pulse ? 0.05 : 0.45) : .black.opacity(state.hasGoal ? 0.05 : 0),
                radius: winning ? (pulse ? 10 : 4) : 3, y: 1)
        .aspectRatio(compact ? 1 : 0.84, contentMode: .fit)
        .onAppear {
            guard !compact, winning || state.status == .inProgress else { return }
            withAnimation(.easeInOut(duration: winning ? 1.8 : 2.5).repeatForever(autoreverses: true)) { pulse = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        guard state.hasGoal else { return "Empty square. Add a goal." }
        var parts = [state.title, state.category.name, state.status.label]
        if winning { parts.append("part of a bingo") } else if oneAway { parts.append("one away from a bingo") }
        return parts.joined(separator: ", ")
    }
}

/// A small colored circle with a check, clock or cross.
struct StatusBadge: View {
    let status: GoalStatus
    var size: CGFloat = 19

    var body: some View {
        if let symbol {
            ZStack {
                Circle().fill(Theme.color(for: status))
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .heavy))
                    .foregroundStyle(Color.white)
            }
            .frame(width: size, height: size)
            .shadow(color: Theme.color(for: status).opacity(0.35), radius: 2, y: 1)
        }
    }

    private var symbol: String? {
        switch status {
        case .completed: "checkmark"
        case .inProgress: "clock"
        case .failed: "xmark"
        case .notStarted: nil
        }
    }
}
