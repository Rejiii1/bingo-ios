import CoreData
import Foundation
import SwiftUI
import UserNotifications

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let key = "appearance"
    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "Match iPhone"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Local notifications when someone else in the family finishes a goal. Runs
/// when iCloud changes arrive (including background wake-ups from CloudKit's
/// silent pushes), so there's no server involved.
final class FamilyNotifications: ObservableObject {
    static let shared = FamilyNotifications()

    @Published private(set) var enabled: Bool
    @Published private(set) var denied = false
    private let defaults = UserDefaults.standard
    private var observer: NSObjectProtocol?
    private let enabledKey = "notifications.familyFinished"
    private let seenKey = "notifications.lastSeen"

    init() {
        enabled = defaults.bool(forKey: enabledKey)
    }

    @MainActor
    func setEnabled(_ on: Bool) async {
        if on {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            denied = !granted
            enabled = granted
            defaults.set(Date(), forKey: seenKey)
        } else {
            enabled = false
        }
        defaults.set(enabled, forKey: enabledKey)
    }

    func start(_ persistence: Persistence, identity: Identity) {
        guard observer == nil, persistence.mode == .iCloud else { return }
        if defaults.object(forKey: seenKey) == nil { defaults.set(Date(), forKey: seenKey) }
        observer = NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange, object: persistence.container.persistentStoreCoordinator, queue: .main
        ) { [weak self] _ in
            self?.check(persistence, me: identity.userID)
        }
    }

    private func check(_ persistence: Persistence, me: String) {
        guard enabled, let since = defaults.object(forKey: seenKey) as? Date else { return }
        let request = NSFetchRequest<Goal>(entityName: "Goal")
        request.predicate = NSPredicate(format: "completedAt > %@ AND board.ownerID != %@ AND board.family != nil", since as NSDate, me)
        let goals = (try? persistence.context.fetch(request)) ?? []
        defaults.set(Date(), forKey: seenKey)
        for goal in goals.prefix(5) where !goal.isEmpty {
            let content = UNMutableNotificationContent()
            content.title = "\(goal.board?.ownerDisplayName ?? "Someone") finished a goal 🎉"
            content.body = goal.titleText
            content.sound = .default
            let request = UNNotificationRequest(identifier: goal.objectID.uriRepresentation().absoluteString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }
}
