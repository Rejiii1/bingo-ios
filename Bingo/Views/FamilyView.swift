import CloudKit
import CoreData
import SwiftUI
import UIKit

struct FamilyTab: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @FetchRequest(fetchRequest: FamilyTab.familyRequest) private var families: FetchedResults<Family>
    @FetchRequest(fetchRequest: CardTab.request) private var boards: FetchedResults<Board>

    static var familyRequest: NSFetchRequest<Family> {
        let r = NSFetchRequest<Family>(entityName: "Family")
        r.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]
        return r
    }

    @State private var confirmDelete: Family?

    var body: some View {
        NavigationStack {
            Group {
                if families.count > 1 {
                    List {
                        Section {
                            ForEach(families, id: \.objectID) { family in
                                NavigationLink {
                                    FamilyView(family: family)
                                        .navigationTitle(family.displayName)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(family.displayName).font(.headline)
                                        Text(persistence.isInSharedStore(family) ? "Shared with you" : "You created this")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .swipeActions {
                                    if !persistence.isInSharedStore(family) {
                                        Button("Delete", role: .destructive) { confirmDelete = family }
                                    }
                                }
                            }
                        } footer: {
                            Text("Swipe left on a family you created to delete it.")
                        }
                    }
                } else if let family = families.first {
                    FamilyView(family: family)
                } else {
                    NoFamilyView(current: BoardStore.current(in: Array(boards), owner: identity.owner))
                }
            }
            .navigationTitle(families.count == 1 ? families[0].displayName : "Family")
            .confirmationDialog("Delete this family?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), titleVisibility: .visible) {
                Button("Delete family", role: .destructive) {
                    if let family = confirmDelete {
                        for board in family.allBoards where identity.isMine(board) {
                            BoardStore.leave(board, in: persistence)
                        }
                        BoardStore.delete(family, in: persistence.context)
                    }
                    confirmDelete = nil
                }
            } message: {
                Text("Your own card is kept as a solo card. Anyone you invited loses access, and their cards in it are removed.")
            }
        }
    }
}

private struct NoFamilyView: View {
    @Environment(\.persistence) private var persistence
    let current: Board?
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "person.3.fill")
                .font(.system(size: 56))
                .foregroundStyle(Theme.purple.gradient)
            Text("Play together")
                .font(.title.bold())
            Text("Make a family, invite people through Messages, and see each other's cards. Everyone keeps their own card and can cheer on the others.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Spacer()
            if persistence.canShare {
                Button {
                    naming = true
                } label: {
                    Text("Create a family").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                Text("Got an invite? Open the link in Messages and it shows up here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Label("Sign in to iCloud in the Settings app to share with family.", systemImage: "icloud.slash")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .alert("Name your family", isPresented: $naming) {
            TextField("The Bingo Crew", text: $name)
            Button("Create") {
                BoardStore.createFamily(named: name, bringing: current, in: persistence)
                name = ""
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your current card joins the family.")
        }
    }
}

struct FamilyView: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @ObservedObject var family: Family
    @FetchRequest private var boards: FetchedResults<Board>
    @FetchRequest(fetchRequest: CardTab.request) private var allBoards: FetchedResults<Board>

    @State private var inviting = false
    @State private var inviteError: String?
    @State private var preparing = false

    init(family: Family) {
        self.family = family
        let r = NSFetchRequest<Board>(entityName: "Board")
        r.predicate = NSPredicate(format: "family == %@ AND archivedAt == nil", family)
        r.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]
        _boards = FetchRequest(fetchRequest: r)
    }

    var body: some View {
        let mine = boards.first { identity.isMine($0) }
        let myCurrent = BoardStore.current(in: Array(allBoards), owner: identity.owner)
        List {
            Section("Cards") {
                ForEach(boards, id: \.objectID) { board in
                    NavigationLink {
                        CardView(board: board, editable: identity.isMine(board))
                    } label: {
                        MemberRow(board: board, isMine: identity.isMine(board))
                    }
                }
                if mine == nil, let myCurrent {
                    Button {
                        BoardStore.join(myCurrent, to: family, in: persistence)
                    } label: {
                        Label("Add my \(String(myCurrent.year)) card", systemImage: "plus.circle.fill")
                    }
                } else if mine == nil {
                    Text("Start a card on the My Card tab, then add it here.")
                        .foregroundStyle(.secondary)
                }
            }

            FeedSection(boards: Array(boards))

            Section {
                if persistence.canShare, let id = persistence.cloudKitContainerID {
                    if !persistence.isInSharedStore(family) {
                        ShareLink(
                            item: FamilyInvite(familyID: family.objectID, containerID: id),
                            preview: SharePreview("Join \(family.displayName) on Bucket List Bingo")
                        ) {
                            Label("Invite people", systemImage: "person.badge.plus")
                        }
                    }
                    if persistence.existingShare(for: family) != nil {
                        Button {
                            Task { await manage() }
                        } label: {
                            Label(preparing ? "Opening…" : (persistence.isInSharedStore(family) ? "See who's in / leave" : "Manage people"),
                                  systemImage: "person.2.badge.gearshape")
                        }
                        .disabled(preparing)
                    }
                }
                if let mine {
                    Button("Take my card out of this family", role: .destructive) {
                        BoardStore.leave(mine, in: persistence)
                    }
                }
            } footer: {
                Text("Invites go through Messages or Mail. Everyone needs an Apple Account with iCloud. Cards and photos are stored in the family creator's iCloud.")
            }
        }
        .alert("Couldn't prepare the invite", isPresented: Binding(get: { inviteError != nil }, set: { if !$0 { inviteError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(inviteError ?? "")
        }
    }

    @MainActor
    private func manage() async {
        preparing = true
        defer { preparing = false }
        do {
            let (share, container) = try await persistence.share(family)
            CloudSharing.present(share: share, container: container, family: family, persistence: persistence)
        } catch {
            SyncLog.shared.add("Open sharing", ok: false, error: error)
            inviteError = "Check that you're signed in to iCloud and online, then try again."
        }
    }
}

/// What the Invite button hands to the system share sheet. The share is only
/// created (or reused) when the person actually picks Messages, Mail or Copy Link.
struct FamilyInvite: Transferable {
    let familyID: NSManagedObjectID
    let containerID: String

    static var transferRepresentation: some TransferRepresentation {
        CKShareTransferRepresentation { invite in
            let options = CKAllowedSharingOptions(
                allowedParticipantPermissionOptions: .readWrite,
                allowedParticipantAccessOptions: .specifiedRecipientsOnly
            )
            return .prepareShare(container: CKContainer(identifier: invite.containerID), allowedSharingOptions: options) {
                try await FamilyInvite.makeShare(invite.familyID)
            }
        }
    }

    /// Creates the family's share (or returns the existing one) on the main
    /// actor, where the view context lives.
    @MainActor
    static func makeShare(_ id: NSManagedObjectID) async throws -> CKShare {
        let persistence = Persistence.shared
        do {
            guard let family = try persistence.context.existingObject(with: id) as? Family else {
                throw CocoaError(.fileNoSuchFile)
            }
            SyncLog.shared.add("Create invite: started", ok: true)
            let (share, _) = try await persistence.share(family)
            SyncLog.shared.add("Create invite: \(share.url == nil ? "no link yet" : "link ready")", ok: share.url != nil)
            return share
        } catch {
            SyncLog.shared.add("Create invite", ok: false, error: error)
            throw error
        }
    }
}

private struct MemberRow: View {
    @ObservedObject var board: Board
    let isMine: Bool

    var body: some View {
        let snap = board.snapshot
        let stats = Stats.card(snap)
        HStack(spacing: 14) {
            MiniGrid(squares: snap)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(isMine ? "You" : board.ownerDisplayName).font(.headline)
                Text("\(stats.completed) of \(stats.total) done · \(stats.lines) \(stats.lines == 1 ? "bingo" : "bingos")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Recent completions and progress notes across the family's cards.
private struct FeedSection: View {
    let boards: [Board]

    struct Item: Identifiable {
        let id: NSManagedObjectID
        let who: String
        let text: String
        let goalTitle: String
        let date: Date
        let thumbnail: Data?
        let isCompletion: Bool
    }

    var body: some View {
        let items = feed()
        if !items.isEmpty {
            Section("Recent") {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.isCompletion ? "checkmark.seal.fill" : "text.bubble.fill")
                            .foregroundStyle(item.isCompletion ? Theme.green : Theme.blue)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(item.who) \(item.isCompletion ? "finished" : "made progress on") \(item.goalTitle)")
                                .font(.subheadline.weight(.semibold))
                            if !item.text.isEmpty { Text(item.text).font(.subheadline) }
                            Text(item.date.formatted(.relative(presentation: .named)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if let data = item.thumbnail, let ui = UIImage(data: data) {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }
                }
            }
        }
    }

    private func feed() -> [Item] {
        var out: [Item] = []
        for board in boards {
            for goal in board.goals ?? [] where !goal.isEmpty {
                if goal.status == .completed, let done = goal.completedAt {
                    out.append(Item(id: goal.objectID, who: board.ownerDisplayName, text: "", goalTitle: goal.titleText,
                                    date: done, thumbnail: nil, isCompletion: true))
                }
                for e in goal.entries ?? [] {
                    out.append(Item(id: e.objectID, who: board.ownerDisplayName, text: e.noteText, goalTitle: goal.titleText,
                                    date: e.time, thumbnail: e.thumbnail, isCompletion: false))
                }
            }
        }
        return Array(out.sorted { $0.date > $1.date }.prefix(30))
    }
}

/// Presents Apple's share sheet for inviting people and managing who's in.
enum CloudSharing {
    static func present(share: CKShare, container: CKContainer, family: Family, persistence: Persistence) {
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowReadWrite, .allowPrivate]
        let delegate = Delegate(family: family, persistence: persistence)
        controller.delegate = delegate
        objc_setAssociatedObject(controller, &Delegate.key, delegate, .OBJC_ASSOCIATION_RETAIN)
        topViewController()?.present(controller, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    final class Delegate: NSObject, UICloudSharingControllerDelegate {
        static var key: UInt8 = 0
        let family: Family
        let persistence: Persistence

        init(family: Family, persistence: Persistence) {
            self.family = family
            self.persistence = persistence
        }

        func itemTitle(for csc: UICloudSharingController) -> String? { family.displayName }

        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {}

        func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) {
            if let share = csc.share { persistence.persistUpdated(share, for: family) }
        }

        func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
            if let share = csc.share { persistence.stoppedSharing(share, for: family) }
        }
    }
}
