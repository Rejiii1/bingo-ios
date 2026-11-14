import SwiftData
import SwiftUI

@main
struct BingoApp: App {
    private let container: ModelContainer
    private let mode: Persistence.Mode

    init() {
        let (c, m) = Persistence.makeContainer()
        container = c
        mode = m
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.storeMode, mode)
                .tint(Theme.purple)
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            CardTab()
                .tabItem { Label("My Card", systemImage: "square.grid.3x3.fill") }
            ArchiveView()
                .tabItem { Label("Archive", systemImage: "archivebox") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}

private struct StoreModeKey: EnvironmentKey {
    static let defaultValue: Persistence.Mode = .localOnly
}

extension EnvironmentValues {
    var storeMode: Persistence.Mode {
        get { self[StoreModeKey.self] }
        set { self[StoreModeKey.self] = newValue }
    }
}
