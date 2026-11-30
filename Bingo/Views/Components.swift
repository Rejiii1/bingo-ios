import SwiftUI

// Shared building blocks for the app's look (not used by the widget).

/// A white rounded card with a hairline border, optionally with a header row.
struct Card<Content: View>: View {
    var title: String?
    var symbol: String?
    var tint: Color = Theme.purple
    var trailing: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                HStack(spacing: 8) {
                    if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if let trailing {
                        Text(trailing)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                Divider().overlay(Theme.border)
            }
            VStack(alignment: .leading, spacing: 12) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }
}

/// The big gradient banner: percent, progress bar and colored stat chips.
struct HeroBanner: View {
    var label: String
    var title: String?
    var done: Int
    var total: Int
    var active: Int
    var lines: Int
    var blackout = false

    private var rate: Int { Stats.percent(done, of: total) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
                if let title {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Color.white.opacity(0.95))
                        .lineLimit(1)
                }
                HStack(alignment: .center, spacing: 16) {
                    VStack(spacing: 2) {
                        Text("\(rate)%")
                            .font(.system(size: 40, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(label.uppercased())
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1)
                            .opacity(0.7)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(done) of \(total) goals done")
                            .font(.subheadline.weight(.medium))
                            .opacity(0.92)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.22))
                                Capsule().fill(Color.white)
                                    .frame(width: max(8, geo.size.width * CGFloat(rate) / 100))
                                    .animation(.spring(duration: 0.7), value: rate)
                            }
                        }
                        .frame(height: 10)
                        HStack(spacing: 12) {
                            chip(Theme.green, "\(done) done")
                            chip(Theme.amber, "\(active) active")
                            chip(Theme.gold, blackout ? "Blackout!" : "\(lines) \(lines == 1 ? "bingo" : "bingos")")
                        }
                    }
                }
            }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // Decorative circles sit behind the content and never change its size.
            ZStack(alignment: .topLeading) {
                Theme.brand
                Circle().fill(Color.white.opacity(0.07)).frame(width: 150, height: 150).offset(x: 220, y: -70)
                Circle().fill(Color.white.opacity(0.06)).frame(width: 90, height: 90).offset(x: -30, y: 70)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Theme.purple.opacity(0.25), radius: 16, y: 8)
        .accessibilityElement(children: .combine)
    }

    private func chip(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.system(size: 11, weight: .semibold)).opacity(0.85)
        }
    }
}

/// Gradient pill button, pressed state scales down a touch.
struct BrandButtonStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .padding(.vertical, 15)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .foregroundStyle(prominent ? Color.white : Theme.purple)
            .background {
                if prominent {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.brandFlat)
                } else {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.purple.opacity(0.1))
                }
            }
            .shadow(color: prominent ? Theme.purple.opacity(configuration.isPressed ? 0.1 : 0.3) : .clear, radius: 10, y: 5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// Bingo balls drifting behind the welcome screens.
struct FloatingBalls: View {
    private struct Ball: Identifiable {
        let id: Int
        let letter: String
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let color: Color
        let delay: Double
    }

    private let balls: [Ball] = [
        Ball(id: 0, letter: "B", x: 0.12, y: 0.12, size: 64, color: Theme.blue, delay: 0),
        Ball(id: 1, letter: "I", x: 0.85, y: 0.18, size: 52, color: Theme.red, delay: 0.8),
        Ball(id: 2, letter: "N", x: 0.78, y: 0.72, size: 70, color: Theme.green, delay: 1.6),
        Ball(id: 3, letter: "G", x: 0.14, y: 0.78, size: 56, color: Theme.amber, delay: 0.4),
        Ball(id: 4, letter: "O", x: 0.52, y: 0.06, size: 44, color: Theme.purple, delay: 1.2),
    ]
    @State private var float = false

    var body: some View {
        GeometryReader { geo in
            ForEach(balls) { b in
                ZStack {
                    Circle().fill(b.color.gradient)
                    Circle().fill(Color.white).padding(b.size * 0.2)
                    Text(b.letter)
                        .font(.system(size: b.size * 0.32, weight: .heavy, design: .rounded))
                        .foregroundStyle(b.color)
                }
                .frame(width: b.size, height: b.size)
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                .opacity(0.9)
                .rotationEffect(.degrees(float ? 6 : -4))
                .position(x: b.x * geo.size.width, y: b.y * geo.size.height + (float ? -14 : 10))
                .animation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true).delay(b.delay), value: float)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { float = true }
    }
}

extension View {
    /// The app's page background behind scroll views and lists.
    func pageBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.page.ignoresSafeArea())
    }
}
