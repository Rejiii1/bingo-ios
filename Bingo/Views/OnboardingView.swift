import SwiftUI

/// Three quick screens on first launch: the card, progress, and family. The
/// last one asks for a name so family sees who's who.
struct OnboardingView: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @AppStorage(OnboardingView.doneKey) private var done = false
    @State private var page = 0
    @State private var name = ""

    static let doneKey = "onboarding.done"

    private struct Page {
        let symbol: String
        let title: String
        let body: String
    }

    private let pages = [
        Page(symbol: "square.grid.3x3.fill", title: "Your year, as a bingo card",
             body: "Pick 16 goals, big and small. Finish four in a row for a bingo, all sixteen for a blackout."),
        Page(symbol: "camera.fill", title: "Log the moments",
             body: "Add notes and photos as you go. Mark goals in progress or done, and share your wins."),
        Page(symbol: "person.3.fill", title: "Play with your family",
             body: "Invite family through Messages. See each other's cards, cheer with reactions, and race to bingo."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    pageView(pages[i], isLast: i == pages.count - 1)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    finish()
                }
            } label: {
                Text(page < pages.count - 1 ? "Next" : "Get started")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .font(.headline)
            .foregroundStyle(Theme.purple)
            .padding(.vertical, 16)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)

            if page < pages.count - 1 {
                Button("Skip") { finish() }
                    .foregroundStyle(Color.white.opacity(0.85))
                    .padding(.bottom, 16)
            } else {
                Color.clear.frame(height: 36)
            }
        }
        .background {
            ZStack {
                Theme.brand
                FloatingBalls().opacity(0.5)
            }
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .onAppear { name = identity.displayName }
    }

    private func pageView(_ p: Page, isLast: Bool) -> some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: p.symbol)
                .font(.system(size: 72))
                .foregroundStyle(Color.white)
                .frame(width: 120, height: 120)
                .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            Text(p.title)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
            Text(p.body)
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.white.opacity(0.85))
            if isLast {
                TextField("Your name (shown to family)", text: $name)
                    .textContentType(.givenName)
                    .submitLabel(.done)
                    .onSubmit(finish)
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 8)
            }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 32)
    }

    private func finish() {
        let clean = Clean.text(name, max: 40)
        if !clean.isEmpty && clean != identity.displayName {
            identity.displayName = clean
            BoardStore.rename(identity.owner, in: persistence.context)
        }
        done = true
    }
}
