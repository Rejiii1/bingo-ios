import SwiftUI

/// A 9:16 image of the card for stories and messages.
struct ShareCardView: View {
    let title: String
    let squares: [SquareState]

    var body: some View {
        let stats = Stats.card(squares)
        let winning = BingoRules.winningSquares(squares)
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            Text(title)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Text(headline(stats))
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.gold)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(0..<BingoRules.size, id: \.self) { r in
                    GridRow {
                        ForEach(0..<BingoRules.size, id: \.self) { c in
                            let i = r * BingoRules.size + c
                            SquareView(state: i < squares.count ? squares[i] : SquareState(), winning: winning.contains(i))
                        }
                    }
                }
            }
            .padding(10)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .environment(\.colorScheme, .light)
            Spacer(minLength: 0)
            Text("Made with Bucket List Bingo")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.7))
        }
        .padding(22)
        .frame(width: 360, height: 640)
        .background(
            LinearGradient(colors: [Theme.purple, Theme.deep], startPoint: .top, endPoint: .bottom)
        )
    }

    private func headline(_ s: CardStats) -> String {
        if s.blackout { return "BLACKOUT! All \(s.total) done" }
        let bingos = s.lines == 0 ? "" : " · \(s.lines) BINGO\(s.lines == 1 ? "" : "S")"
        return "\(s.completed) of \(s.total) done\(bingos)"
    }
}

struct ShareCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let squares: [SquareState]
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let image {
                    let picture = Image(uiImage: image)
                    picture
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(radius: 10, y: 4)
                    ShareLink(item: picture, preview: SharePreview(title, image: picture)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                } else {
                    ProgressView()
                }
            }
            .padding()
            .navigationTitle("Share your card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .onAppear(perform: render)
    }

    private func render() {
        let renderer = ImageRenderer(content: ShareCardView(title: title, squares: squares))
        renderer.scale = 3
        image = renderer.uiImage
    }
}

struct CelebrationView: View {
    let event: BingoRules.Event
    var onDone: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.45 : 0).ignoresSafeArea()
            ConfettiView()
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 64, weight: .black, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [Theme.gold, Theme.amber], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Theme.purple.opacity(0.6), radius: 20)
                Text(subtitle)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
            .scaleEffect(shown ? 1 : 0.3)
            .opacity(shown ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { onDone() }
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { shown = true } }
        .task {
            try? await Task.sleep(for: .seconds(3))
            onDone()
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(title) \(subtitle)")
    }

    private var title: String {
        switch event {
        case .blackout: "BLACKOUT!"
        case .bingo(let n): n > 1 ? "\(n)× BINGO!" : "BINGO!"
        case .none: ""
        }
    }

    private var subtitle: String {
        switch event {
        case .blackout: "Every goal on your card is done."
        case .bingo: "Four in a row. Keep going!"
        case .none: ""
        }
    }
}

private struct ConfettiView: View {
    struct Piece: Identifiable {
        let id = UUID()
        let x = Double.random(in: 0...1)
        let delay = Double.random(in: 0...0.6)
        let duration = Double.random(in: 1.2...2.2)
        let spin = Double.random(in: 180...720)
        let size = Double.random(in: 6...11)
        let color = Theme.confetti.randomElement() ?? Theme.amber
    }

    @State private var pieces = (0..<70).map { _ in Piece() }
    @State private var fall = false

    var body: some View {
        GeometryReader { geo in
            ForEach(pieces) { p in
                RoundedRectangle(cornerRadius: 2)
                    .fill(p.color)
                    .frame(width: p.size, height: p.size * 1.6)
                    .rotationEffect(.degrees(fall ? p.spin : 0))
                    .position(x: p.x * geo.size.width, y: fall ? geo.size.height + 30 : -30)
                    .animation(.easeIn(duration: p.duration).delay(p.delay), value: fall)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { fall = true }
    }
}
