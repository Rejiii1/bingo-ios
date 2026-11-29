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

    /// Cards shown here: everyone's current card in my family (or families),
    /// plus my own current card if it isn't in one.
    private var shownBoards: [Board] {
        let all = Array(boards)
        let familyIDs = Set(all.filter { identity.isMine($0) }.compactMap { $0.family?.objectID })
        var out = all.filter { b in b.family.map { familyIDs.contains($0.objectID) } ?? false }
        if let mine = BoardStore.current(in: all, owner: identity.owner), !out.contains(mine) {
            out.insert(mine, at: 0)
        }
        return out.sorted { a, b in
            if identity.isMine(a) != identity.isMine(b) { return identity.isMine(a) }
            return a.ownerDisplayName < b.ownerDisplayName
        }
    }

    var body: some View {
        let _ = (goals.count, entries.count, reactions.count)
        let shown = shownBoards
        let family = shown.first { identity.isMine($0) }?.family
        let summary = FamilySummary(boards: shown)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if shown.isEmpty {
                        ContentUnavailableView(
                            "Nothing here yet",
                            systemImage: "square.grid.3x3",
                            description: Text("Start your card on the My Card tab. Progress, photos and your family's updates show up here.")
                        )
                        .padding(.top, 40)
                    } else {
                        ProgressHero(summary: summary, title: family?.displayName ?? "Your year")
                        if shown.count > 1 { MembersCard(boards: shown, isMine: identity.isMine) }
                        if !summary.photos.isEmpty { PhotosCard(photos: summary.photos) { viewing = $0 } }
                        ActivityCard(items: summary.activity)
                        if summary.total > 0 { CategoryProgressView(stats: summary.combined) }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Home")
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
        photos = allPictures.filter { $0.0.thumbnail != nil }.sorted { $0.1 > $1.1 }.prefix(12).map { $0.0 }
        activity = Array(activity.sorted { $0.date > $1.date }.prefix(30))
    }
}

private struct ProgressHero: View {
    let summary: FamilySummary
    let title: String

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Theme.purple.opacity(0.15), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: CGFloat(summary.rate) / 100)
                    .stroke(Theme.purple.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(summary.rate)%")
                    .font(.title3.weight(.heavy).monospacedDigit())
                    .fontDesign(.rounded)
            }
            .frame(width: 92, height: 92)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title3.bold()).lineLimit(1)
                Label("\(summary.completed) of \(summary.total) goals done", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Theme.green)
                Label("\(summary.inProgress) in progress", systemImage: "circle.lefthalf.filled")
                    .foregroundStyle(Theme.blue)
                Label("\(summary.lines) \(summary.lines == 1 ? "bingo" : "bingos")", systemImage: "star.fill")
                    .foregroundStyle(Theme.amber)
            }
            .font(.subheadline)
            Spacer(minLength: 0)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct MembersCard: View {
    let boards: [Board]
    let isMine: (Board) -> Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Everyone").font(.headline)
            ForEach(boards, id: \.objectID) { board in
                let s = Stats.card(board.snapshot)
                NavigationLink {
                    CardView(board: board, editable: isMine(board) && !board.isArchived)
                } label: {
                    HStack(spacing: 12) {
                        AvatarView(name: board.ownerDisplayName, photo: board.avatar, colorHex: board.avatarColor, size: 40)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(isMine(board) ? "You" : board.ownerDisplayName).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(s.completed)/\(s.total)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                                if s.lines > 0 {
                                    Text("★\(s.lines)").font(.caption.weight(.bold)).foregroundStyle(Theme.amber)
                                }
                            }
                            ProgressView(value: Double(s.completed), total: Double(max(s.total, 1)))
                                .tint(Theme.purple)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct PhotosCard: View {
    let photos: [LogEntry.Picture]
    let onTap: (LogEntry.Picture) -> Void
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recent photos").font(.headline)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(photos) { entry in
                    if let data = entry.thumbnail, let ui = UIImage(data: data) {
                        Button { onTap(entry) } label: {
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(Image(uiImage: ui).resizable().scaledToFill())
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct ActivityCard: View {
    let items: [FamilySummary.Activity]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Activity").font(.headline)
            if items.isEmpty {
                Text("Finish a goal or log some progress and it shows up here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                HStack(alignment: .top, spacing: 12) {
                    AvatarView(name: item.who, photo: item.avatar, colorHex: item.avatarColor, size: 32)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: item.isCompletion ? "checkmark.seal.fill" : "text.bubble.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(item.isCompletion ? Theme.green : Theme.blue)
                                .background(Circle().fill(Color(.secondarySystemGroupedBackground)))
                                .offset(x: 4, y: 4)
                        }
                    VStack(alignment: .leading, spacing: 3) {
                        (Text(item.who).bold() + Text(item.isCompletion ? " finished " : " made progress on ") + Text(item.goal).bold())
                            .font(.subheadline)
                        if !item.note.isEmpty { Text(item.note).font(.subheadline).foregroundStyle(.secondary) }
                        HStack(spacing: 6) {
                            Text(item.date.formatted(.relative(presentation: .named)))
                            if !item.reactions.isEmpty { Text(item.reactions.joined()) }
                        }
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
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
