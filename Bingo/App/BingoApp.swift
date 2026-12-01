import CloudKit
import Combine
import CoreData
import SwiftUI
import UIKit
import UserNotifications

@main
struct BingoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var identity = Identity.shared
    @AppStorage(Appearance.key) private var appearance = Appearance.system.rawValue
    private let persistence = Persistence.shared

    init() {
        DemoData.prepareDefaults()
        DemoData.seed(Persistence.shared)
        // Rounded, heavy navigation titles to match the app's look.
        func rounded(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            guard let d = base.fontDescriptor.withDesign(.rounded) else { return base }
            return UIFont(descriptor: d, size: size)
        }
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: rounded(34, .heavy)]
        UINavigationBar.appearance().titleTextAttributes = [.font: rounded(17, .bold)]
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(Appearance(rawValue: appearance)?.scheme)
                .environment(\.managedObjectContext, persistence.context)
                .environment(\.persistence, persistence)
                .environmentObject(identity)
                .tint(Theme.purple)
                .task {
                    await identity.resolve(using: persistence)
                    identity.adoptProfile(from: BoardStore.allBoards(persistence.context))
                    BoardStore.syncAllMirrors(identity.owner, in: persistence)
                    FamilyNotifications.shared.start(persistence, identity: identity)
                }
        }
    }
}

struct RootView: View {
    @AppStorage(OnboardingView.doneKey) private var onboarded = false
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }
            CardTab()
                .tabItem { Label("My Card", systemImage: "square.grid.3x3.fill") }
            FamilyTab()
                .tabItem { Label("Family", systemImage: "person.3.fill") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        // A family shared with me arrives through iCloud; put my card in it.
        .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange).receive(on: RunLoop.main)) { _ in
            BoardStore.autoAddMyCard(identity.owner, in: persistence)
        }
        .onAppear { BoardStore.autoAddMyCard(identity.owner, in: persistence) }
        .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { onboarded = !$0 })) {
            OnboardingView()
        }
    }
}

/// Accepting a family invite arrives through the scene delegate, so SwiftUI
/// needs a small UIKit bridge.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            Persistence.shared.accept(metadata)
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        Persistence.shared.accept(cloudKitShareMetadata)
    }
}

private struct PersistenceKey: EnvironmentKey {
    static let defaultValue: Persistence = .shared
}

extension EnvironmentValues {
    var persistence: Persistence {
        get { self[PersistenceKey.self] }
        set { self[PersistenceKey.self] = newValue }
    }
}
