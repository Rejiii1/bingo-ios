import SwiftUI
import WidgetKit

@main
struct BingoWidgetBundle: WidgetBundle {
    var body: some Widget {
        CardWidget()
        ProgressWidget()
    }
}

struct CardEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct CardProvider: TimelineProvider {
    func placeholder(in context: Context) -> CardEntry {
        CardEntry(date: Date(), snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (CardEntry) -> Void) {
        let snap = WidgetSnapshot.load()
        completion(CardEntry(date: Date(), snapshot: context.isPreview ? (snap ?? .sample) : snap))
    }

    /// The app reloads widgets whenever the card changes, so one entry is enough.
    func getTimeline(in context: Context, completion: @escaping (Timeline<CardEntry>) -> Void) {
        completion(Timeline(entries: [CardEntry(date: Date(), snapshot: WidgetSnapshot.load())], policy: .never))
    }
}

struct CardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CardWidget", provider: CardProvider()) { entry in
            CardWidgetView(snapshot: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Bingo card")
        .description("Your goal card at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct ProgressWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ProgressWidget", provider: CardProvider()) { entry in
            ProgressWidgetView(snapshot: entry.snapshot)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Goal progress")
        .description("How many goals you've finished this year.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct CardWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot?

    var body: some View {
        if let snapshot {
            switch family {
            case .systemSmall: small(snapshot)
            case .systemMedium: medium(snapshot)
            default: large(snapshot)
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.title)
                    .foregroundStyle(Theme.purple)
                Text("Start your card in Bucket List Bingo")
                    .font(.caption.weight(.semibold))
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func small(_ s: WidgetSnapshot) -> some View {
        let stats = s.stats
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(stats.completed)/\(stats.total)")
                    .font(.headline.weight(.heavy).monospacedDigit())
                Spacer(minLength: 0)
                if stats.lines > 0 {
                    Text(stats.blackout ? "ALL" : "\(stats.lines)×")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Theme.amber)
                }
            }
            MiniGrid(squares: s.squares)
                .aspectRatio(1, contentMode: .fit)
        }
    }

    private func medium(_ s: WidgetSnapshot) -> some View {
        let stats = s.stats
        return HStack(spacing: 14) {
            MiniGrid(squares: s.squares)
                .aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 4) {
                Text(s.title)
                    .font(.headline)
                    .lineLimit(1)
                Text("\(stats.completed) of \(stats.total) done")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(bingoLine(stats))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(stats.lines > 0 ? Theme.amber : .secondary)
                Spacer(minLength: 0)
                if let next = s.oneAwayTitles.first {
                    Label(next, systemImage: "target")
                        .font(.caption)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func large(_ s: WidgetSnapshot) -> some View {
        let stats = s.stats
        let winning = BingoRules.winningSquares(s.squares)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(s.title).font(.headline).lineLimit(1)
                Spacer()
                Text("\(stats.completed)/\(stats.total) · \(bingoLine(stats))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(0..<BingoRules.size, id: \.self) { r in
                    GridRow {
                        ForEach(0..<BingoRules.size, id: \.self) { c in
                            let i = r * BingoRules.size + c
                            SquareView(state: s.squares[i], winning: winning.contains(i), compact: true)
                        }
                    }
                }
            }
        }
    }

    private func bingoLine(_ stats: CardStats) -> String {
        if stats.blackout { return "Blackout!" }
        switch stats.lines {
        case 0: return "No bingo yet"
        case 1: return "1 bingo"
        default: return "\(stats.lines) bingos"
        }
    }
}

struct ProgressWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot?

    var body: some View {
        let stats = snapshot?.stats ?? CardStats()
        let total = max(stats.total, 1)
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(stats.completed), in: 0...Double(total)) {
                Image(systemName: "square.grid.3x3.fill")
            } currentValueLabel: {
                Text("\(stats.completed)")
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryInline:
            Text(snapshot == nil ? "Bucket List Bingo" : "\(stats.completed)/\(stats.total) goals done")
        default:
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot?.title ?? "Bucket List Bingo")
                    .font(.headline)
                    .widgetAccentable()
                Text(snapshot == nil ? "Start your card" : "\(stats.completed) of \(stats.total) done")
                Text(stats.blackout ? "Blackout!" : (stats.lines == 1 ? "1 bingo" : "\(stats.lines) bingos"))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
