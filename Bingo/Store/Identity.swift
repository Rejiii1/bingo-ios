import CloudKit
import Foundation

/// Who "me" is, for card ownership and reactions. Uses the iCloud user record
/// name (the same on all of a user's devices, opaque, never shown). Until that
/// is known, a random local ID stands in and is swapped out once resolved.
struct Owner: Equatable {
    var id: String
    var name: String
    var avatar: Data? = nil
    var color: String = ""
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
        avatarColor = defaults.string(forKey: "identity.avatarColor") ?? ""
        avatar = try? Data(contentsOf: Identity.avatarURL)
    }

    @Published var avatar: Data? {
        didSet { Identity.writeAvatar(avatar) }
    }
    @Published var avatarColor: String {
        didSet { defaults.set(avatarColor, forKey: "identity.avatarColor") }
    }

    private static var avatarURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("avatar.jpg")
    }

    private static func writeAvatar(_ data: Data?) {
        if let data {
            try? data.write(to: avatarURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } else {
            try? FileManager.default.removeItem(at: avatarURL)
        }
    }

    var owner: Owner {
        Owner(id: userID, name: displayName.isEmpty ? "Me" : displayName, avatar: avatar, color: avatarColor)
    }

    /// On a new device, picks up the picture already set on my synced cards.
    func adoptProfile(from boards: [Board]) {
        guard avatar == nil, avatarColor.isEmpty,
              let b = boards.filter({ isMine($0) }).max(by: { $0.created < $1.created }) else { return }
        if let a = b.avatar { avatar = a }
        if let c = b.avatarColor, !c.isEmpty { avatarColor = c }
        if displayName.isEmpty, let n = b.ownerName, !n.isEmpty, n != "Me" { displayName = n }
    }
    var isResolved: Bool { !userID.hasPrefix("local-") }

    /// My own card (not one I keep for someone without a phone).
    func isMine(_ board: Board) -> Bool { board.ownerID == userID && !board.isManaged }

    /// I can edit my own cards, and anyone in the family can edit a card kept
    /// for someone without a phone.
    func canEdit(_ board: Board) -> Bool { !board.isMirror && (board.isManaged || board.ownerID == userID) }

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
