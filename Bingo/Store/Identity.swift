import CloudKit
import Foundation

/// Who "me" is, for card ownership and reactions. Uses the iCloud user record
/// name (the same on all of a user's devices, opaque, never shown). Until that
/// is known, a random local ID stands in and is swapped out once resolved.
struct Owner: Equatable {
    var id: String
    var name: String
}

final class Identity: ObservableObject {
    static let shared = Identity()

    private let defaults: UserDefaults
    @Published private(set) var userID: String
    @Published var displayName: String {
        didSet { defaults.set(displayName, forKey: Keys.name) }
    }

    private enum Keys {
        static let id = "identity.userID"
        static let name = "identity.displayName"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let saved = defaults.string(forKey: Keys.id) {
            userID = saved
        } else {
            let local = "local-" + UUID().uuidString
            defaults.set(local, forKey: Keys.id)
            userID = local
        }
        displayName = defaults.string(forKey: Keys.name) ?? ""
    }

    var owner: Owner { Owner(id: userID, name: displayName.isEmpty ? "Me" : displayName) }
    var isResolved: Bool { !userID.hasPrefix("local-") }

    func isMine(_ board: Board) -> Bool { board.ownerID == userID }

    /// Swaps the local stand-in for the iCloud user ID and re-labels cards made
    /// before it was known.
    @MainActor
    func resolve(using persistence: Persistence) async {
        guard !isResolved, let id = persistence.cloudKitContainerID else { return }
        guard let record = try? await CKContainer(identifier: id).userRecordID() else { return }
        let old = userID
        userID = record.recordName
        defaults.set(userID, forKey: Keys.id)
        BoardStore.reassignOwner(from: old, to: owner, in: persistence)
    }
}
