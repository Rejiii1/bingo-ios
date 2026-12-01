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
    @State private var namingGroup = false
    @State private var newGroupName = ""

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
            .pageBackground()
            .navigationTitle(families.count == 1 ? families[0].displayName : "Groups")
            .toolbar {
                if !families.isEmpty && persistence.canShare {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            newGroupName = ""
                            namingGroup = true
                        } label: {
                            Label("New group", systemImage: "plus")
                        }
                    }
                }
            }
            .alert("New group", isPresented: $namingGroup) {
                TextField("Coworkers, book club…", text: $newGroupName)
                Button("Create") {
                    BoardStore.createFamily(named: newGroupName, bringing: nil, in: persistence)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your card can be in more than one group. You'll add it to the new group next.")
            }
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
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    Theme.brand
                    FloatingBalls()
                    VStack(spacing: 10) {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 44, weight: .semibold))
                        Text("Play together")
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                        Text("See each other's cards, cheer with reactions, and race to bingo.")
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .opacity(0.9)
                            .padding(.horizontal, 24)
                    }
                    .foregroundStyle(Color.white)
                }
                .frame(height: 280)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                Card(title: "How it works", symbol: "sparkles") {
                    step(1, "Create a family", "Your current card joins it.")
                    step(2, "Invite through Messages", "Each person needs their own Apple Account.")
                    step(3, "Everyone adds their card", "You only edit your own; everyone can react.")
                }

                if persistence.canShare {
                    Button {
                        naming = true
                    } label: {
                        Label("Create a family", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(BrandButtonStyle())
                    Text("Got an invite? Don't create a family. Just open the link in Messages and it shows up here.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                } else {
                    Label("Sign in to iCloud in the Settings app to share with family.", systemImage: "icloud.slash")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            .padding()
        }
        .background(Theme.page.ignoresSafeArea())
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

    private func step(_ n: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white)
                .frame(width: 26, height: 26)
                .background(Theme.brandFlat, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(detail).font(.caption).foregroundStyle(Theme.inkSoft)
            }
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
    @State private var renaming = false
    @State private var newName = ""
    @State private var addingManaged = false
    @State private var managedName = ""
    @State private var deletingManaged: Board?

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
                        CardView(board: board, editable: identity.canEdit(board))
                    } label: {
                        MemberRow(board: board, isMine: identity.isMine(board))
                    }
                    .swipeActions {
                        if board.isManaged {
                            Button("Delete", role: .destructive) { deletingManaged = board }
                        }
                    }
                }
                Button {
                    managedName = ""
                    addingManaged = true
                } label: {
                    Label("Add a card for someone without a phone", systemImage: "person.crop.circle.badge.plus")
                }
                if mine == nil, let myCurrent {
                    let elsewhere = myCurrent.family != nil && myCurrent.family != family
                    Button {
                        if elsewhere {
                            BoardStore.addMirror(of: myCurrent, to: family, in: persistence)
                        } else {
                            BoardStore.join(myCurrent, to: family, in: persistence)
                        }
                    } label: {
                        Label(elsewhere ? "Show my \(String(myCurrent.year)) card here too" : "Add my \(String(myCurrent.year)) card",
                              systemImage: "plus.circle.fill")
                    }
                } else if mine == nil {
                    Text("Start a card on the My Card tab, then add it here.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                NavigationLink {
                    CategoryEditorView(family: family)
                } label: {
                    LabeledContent {
                        let total = CategoryRules.totalMinimum(family.categoryInfos)
                        Text(total > 0 ? "\(family.categoryInfos.count) · \(total) required" : "\(family.categoryInfos.count)")
                    } label: {
                        Label("Categories & minimums", systemImage: "square.grid.2x2")
                    }
                }
                Button {
                    newName = family.name ?? ""
                    renaming = true
                } label: {
                    Label("Rename family", systemImage: "pencil")
                }
            } header: {
                Text("Family settings")
            }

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
                        BoardStore.markHandled(family)
                        BoardStore.leave(mine, in: persistence)
                    }
                }
            } footer: {
                Text("Invites go through Messages or Mail. Everyone needs an Apple Account with iCloud. Cards and photos are stored in the family creator's iCloud.")
            }
        }
        .pageBackground()
        .alert("Add a card", isPresented: $addingManaged) {
            TextField("Their name", text: $managedName)
            Button("Add") {
                let name = managedName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                let year = (myCurrent ?? boards.first)?.yearValue ?? YearRollover.suggestedYear()
                BoardStore.createBoard(year: year, owner: identity.owner, family: family, forName: name, in: persistence)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("For a child or anyone without a phone. Everyone in the family can fill it in and update it.")
        }
        .confirmationDialog("Delete \(deletingManaged?.ownerDisplayName ?? "this")'s card?",
                            isPresented: Binding(get: { deletingManaged != nil }, set: { if !$0 { deletingManaged = nil } }),
                            titleVisibility: .visible) {
            Button("Delete card", role: .destructive) {
                if let b = deletingManaged { BoardStore.delete(b, in: persistence.context) }
                deletingManaged = nil
            }
        } message: {
            Text("This removes the card, its notes and photos for everyone. It can't be undone.")
        }
        .alert("Rename family", isPresented: $renaming) {
            TextField("Family name", text: $newName)
            Button("Save") {
                BoardStore.rename(family, to: newName, in: persistence.context)
                Task { await persistence.updateShareTitle(for: family) }
            }
            Button("Cancel", role: .cancel) {}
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
            AvatarView(name: board.ownerDisplayName, photo: board.avatar, colorHex: board.avatarColor, size: 44)
                .overlay(alignment: .bottomTrailing) {
                    MiniGrid(squares: snap)
                        .frame(width: 18, height: 18)
                        .padding(2)
                        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 4))
                        .offset(x: 4, y: 4)
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(isMine ? "You" : board.ownerDisplayName).font(.headline)
                    if board.isManaged {
                        Text("SHARED CARD")
                            .font(.system(size: 9, weight: .heavy))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .foregroundStyle(Theme.purple)
                            .background(Theme.purple.opacity(0.12), in: Capsule())
                    }
                }
                Text("\(stats.completed) of \(stats.total) done · \(stats.lines) \(stats.lines == 1 ? "bingo" : "bingos")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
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
