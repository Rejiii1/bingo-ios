import CoreData
import SwiftUI

/// The first tab: how everyone is doing this year, recent photos and activity.
/// With no family it shows the same for my own card.
struct HomeView: View {
    @EnvironmentObject private var identity: Identity
    @FetchRequest(fetchRequest: HomeView.boardRequest) private var boards: FetchedResults<Board>
    @FetchRequest(fetchRequest: HomeView.goalRequest) private var goals: FetchedResults<Goal>
    @FetchRequest(fetchRequest: HomeView.entryRequest) private var entries: FetchedResults<LogEntry>
    @FetchRequest(fetchRequest: HomeView.reactionRequest) private var reactions: FetchedResults<Reaction>
    @State private var viewing: LogEntry.Picture?

    static var boardRequest: NSFetchRequest<Board> {
        let r = NSFetchRequest<Board>(entityName: "Board")
        r.predicate = NSPredicate(format: "archivedAt == nil")
        r.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]
        return r
    }

    // Goals, entries and reactions are fetched only so the screen refreshes when
    // any of them change; the content itself is read through the boards.
    static var goalRequest: NSFetchRequest<Goal> {
        let r = NSFetchRequest<Goal>(entityName: "Goal")
        r.sortDescriptors = [NSSortDescriptor(key: "updatedAt", ascending: false)]
        return r
    }

    static var entryRequest: NSFetchRequest<LogEntry> {
        let r = NSFetchRequest<LogEntry>(entityName: "LogEntry")
        r.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: false)]
        return r
    }

    static var reactionRequest: NSFetchRequest<Reaction> {
        let r = NSFetchRequest<Reaction>(entityName: "Reaction")
        r.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
        return r
    }

    @AppStorage("home.group") private var selectedGroup = ""

    /// Groups I have a card in (my own, a copy of it, or one I keep for someone).
    private var myGroups: [Family] {
        var seen = Set<NSManagedObjectID>()
        return boards.filter { identity.isMine($0) || ($0.isManaged && $0.ownerID == identity.userID) || identity.canEdit($0) }
            .compactMap(\.family)
            .filter { seen.insert($0.objectID).inserted }
            .sorted { $0.displayName < $1.displayName }
    }

    private var group: Family? {
        let groups = myGroups
        return groups.first { $0.uuid?.uuidString == selectedGroup } ?? groups.first
    }

    /// Cards shown here: everyone's current card in the chosen group, or just
    /// my own card if I'm not in a group.
    private var shownBoards: [Board] {
        let all = Array(boards)
        var out: [Board]
        if let group {
            out = all.filter { $0.family == group }
        } else {
            out = BoardStore.current(in: all, owner: identity.owner).map { [$0] } ?? []
        }
        return out.sorted { a, b in
            if identity.isMine(a) != identity.isMine(b) { return identity.isMine(a) }
            return a.ownerDisplayName < b.ownerDisplayName
        }
    }

    var body: some View {
        let _ = (goals.count, entries.count, reactions.count)
        let shown = shownBoards
        let family = group
        let groups = myGroups
        let summary = FamilySummary(boards: shown)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bucket List Bingo")
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.brand)
                        if let family {
                            if groups.count > 1 {
                                Menu {
                                    ForEach(groups, id: \.objectID) { g in
                                        Button {
                                            selectedGroup = g.uuid?.uuidString ?? ""
                                        } label: {
                                            if g == family { Label(g.displayName, systemImage: "checkmark") } else { Text(g.displayName) }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(family.displayName)
                                        Image(systemName: "chevron.down").font(.caption.weight(.bold))
                                    }
                                    .font(.headline)
                                    .foregroundStyle(Theme.inkSoft)
                                }
                                .accessibilityLabel("Group: \(family.displayName). Switch group")
                            } else {
                                Text(family.displayName)
                                    .font(.headline)
                                    .foregroundStyle(Theme.inkSoft)
                            }
                        }
                    }
                    .padding(.top, 4)
                    .accessibilityAddTraits(.isHeader)
                    if shown.isEmpty {
                        ContentUnavailableView(
                            "Nothing here yet",
                            systemImage: "square.grid.3x3",
                            description: Text("Start your card on the My Card tab. Progress, photos and your family's updates show up here.")
                        )
                        .padding(.top, 40)
                    } else {
                        HeroBanner(label: family == nil ? "complete" : "family", title: nil,
                                   done: summary.completed, total: summary.total, active: summary.inProgress,
                                   lines: summary.lines)
                        if !summary.photos.isEmpty { PhotosCard(photos: summary.photos) { viewing = $0 } }
                        ActivityCard(items: Array(summary.activity.prefix(5)), more: summary.activity.count > 5 ? summary.activity : nil)
                        if summary.total > 0 { CategoryProgressView(stats: summary.combined) }
                        if shown.count > 1 { MembersCard(boards: shown, isMine: identity.isMine, canEdit: identity.canEdit) }
                    }
                }
                .padding()
            }
            .background(Theme.page.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                // Keeps scrolled content from showing through the status bar.
                Color.clear.frame(height: 0).background(.bar, ignoresSafeAreaEdges: .top)
            }
            .sheet(item: $viewing) { pic in PhotoPager(photos: [pic.photo ?? pic.thumbnail].compactMap { $0 }) }
        }
    }
}

/// Totals and feeds across a set of cards. Pure apart from reading the objects.
struct FamilySummary {
    struct Activity: Identifiable {
        let id: NSManagedObjectID
        let who: String
        let avatar: Data?
        let avatarColor: String?
        let goal: String
        let note: String
        let date: Date
        let isCompletion: Bool
        let reactions: [String]
        let thumbnail: Data?
    }

    var total = 0
    var completed = 0
    var inProgress = 0
    var lines = 0
    var combined = CardStats()
    var photos: [LogEntry.Picture] = []
    var activity: [Activity] = []

    var rate: Int { Stats.percent(completed, of: total) }

    init(boards: [Board]) {
        var allPictures: [(LogEntry.Picture, Date)] = []
        for board in boards {
            let snap = board.snapshot
            let s = Stats.card(snap)
            total += s.total
            completed += s.completed
            inProgress += s.inProgress
            lines += s.lines
            for (cat, p) in s.byCategory {
                var c = combined.byCategory[cat] ?? CardStats.CategoryProgress(info: p.info)
                c.total += p.total
                c.completed += p.completed
                combined.byCategory[cat] = c
            }
            for goal in board.goals ?? [] where !goal.isEmpty {
                let emoji = goal.allReactions.compactMap(\.emoji)
                if goal.status == .completed, let done = goal.completedAt {
                    activity.append(Activity(id: goal.objectID, who: board.ownerDisplayName, avatar: board.avatar,
                                             avatarColor: board.avatarColor, goal: goal.titleText, note: "",
                                             date: done, isCompletion: true, reactions: emoji, thumbnail: nil))
                }
                for e in goal.entries ?? [] {
                    let pics = e.allPhotos
                    allPictures += pics.map { ($0, e.time) }
                    activity.append(Activity(id: e.objectID, who: board.ownerDisplayName, avatar: board.avatar,
                                             avatarColor: board.avatarColor, goal: goal.titleText, note: e.noteText,
                                             date: e.time, isCompletion: false, reactions: e.allReactions.compactMap(\.emoji),
                                             thumbnail: pics.first?.thumbnail))
                }
            }
        }
        combined.total = total
        combined.completed = completed
        photos = allPictures.filter { $0.0.thumbnail != nil }.sorted { $0.1 > $1.1 }.prefix(8).map { $0.0 }
        activity = Array(activity.sorted { $0.date > $1.date }.prefix(30))
    }
}

private struct MembersCard: View {
    let boards: [Board]
    let isMine: (Board) -> Bool
    let canEdit: (Board) -> Bool

    var body: some View {
        let ranked = boards.sorted { Stats.card($0.snapshot).completed > Stats.card($1.snapshot).completed }
        Card(title: "Leaderboard", symbol: "trophy.fill", tint: Theme.amber) {
            VStack(spacing: 14) {
                ForEach(Array(ranked.enumerated()), id: \.element.objectID) { index, board in
                    let s = Stats.card(board.snapshot)
                    NavigationLink {
                        CardView(board: board, editable: canEdit(board) && !board.isArchived)
                    } label: {
                        HStack(spacing: 12) {
                            ZStack(alignment: .bottomTrailing) {
                                AvatarView(name: board.ownerDisplayName, photo: board.avatar, colorHex: board.avatarColor, size: 44)
                                if index == 0 && s.completed > 0 {
                                    Image(systemName: "crown.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.gold)
                                        .padding(3)
                                        .background(Theme.card, in: Circle())
                                        .offset(x: 4, y: 4)
                                }
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(isMine(board) ? "You" : board.ownerDisplayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.ink)
                                    if s.lines > 0 {
                                        Text("\(s.lines)× BINGO")
                                            .font(.system(size: 9, weight: .heavy))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .foregroundStyle(Theme.navy)
                                            .background(Theme.goldShine, in: Capsule())
                                    }
                                    Spacer()
                                    Text("\(s.completed)/\(s.total)")
                                        .font(.subheadline.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(Theme.inkSoft)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.subtle)
                                        Capsule().fill(Theme.brandFlat)
                                            .frame(width: max(6, geo.size.width * CGFloat(s.completed) / CGFloat(max(s.total, 1))))
                                    }
                                }
                                .frame(height: 7)
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.inkSoft.opacity(0.6))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct PhotosCard: View {
    let photos: [LogEntry.Picture]
    let onTap: (LogEntry.Picture) -> Void
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        Card(title: "Recent photos", symbol: "photo.on.rectangle.angled") {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(photos) { entry in
                    if let data = entry.thumbnail, let ui = UIImage(data: data) {
                        Button { onTap(entry) } label: {
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(Image(uiImage: ui).resizable().scaledToFill())
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(SquarePressStyle())
                    }
                }
            }
        }
    }
}

private struct ActivityCard: View {
    let items: [FamilySummary.Activity]
    var more: [FamilySummary.Activity]? = nil

    var body: some View {
        Card(title: "Activity", symbol: "bolt.heart.fill", tint: Theme.red) {
            if items.isEmpty {
                Text("Finish a goal or log some progress and it shows up here.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 12) {
                        AvatarView(name: item.who, photo: item.avatar, colorHex: item.avatarColor, size: 36)
                            .overlay(alignment: .bottomTrailing) {
                                StatusBadge(status: item.isCompletion ? .completed : .inProgress, size: 15)
                                    .overlay(Circle().stroke(Theme.card, lineWidth: 2))
                                    .offset(x: 4, y: 4)
                            }
                        VStack(alignment: .leading, spacing: 4) {
                            (Text(item.who).bold() + Text(item.isCompletion ? " finished " : " made progress on ") + Text(item.goal).bold())
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink)
                            if !item.note.isEmpty {
                                Text(item.note)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.inkSoft)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Theme.subtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            HStack(spacing: 6) {
                                Text(item.date.formatted(.relative(presentation: .named)))
                                if !item.reactions.isEmpty {
                                    Text(item.reactions.prefix(6).joined())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(Theme.subtle, in: Capsule())
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(Theme.inkSoft)
                        }
                        Spacer(minLength: 0)
                        if let data = item.thumbnail, let ui = UIImage(data: data) {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }
            if let more {
                NavigationLink {
                    ScrollView {
                        ActivityCard(items: more).padding()
                    }
                    .background(Theme.page.ignoresSafeArea())
                    .navigationTitle("Activity")
                } label: {
                    HStack {
                        Text("See all activity")
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.purple)
                    .padding(.top, 4)
                }
            }
        }
    }
}
