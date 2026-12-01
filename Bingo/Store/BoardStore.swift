import CloudKit
import CoreData
import Foundation

/// All writes go through here so views stay simple and the rules live in one place.
enum BoardStore {
    // MARK: Fetching

    static func fetch<T: NSManagedObject>(_ entity: String, _ predicate: NSPredicate? = nil, in context: NSManagedObjectContext) -> [T] {
        let request = NSFetchRequest<T>(entityName: entity)
        request.predicate = predicate
        return (try? context.fetch(request)) ?? []
    }

    static func allBoards(_ context: NSManagedObjectContext) -> [Board] {
        let boards: [Board] = fetch("Board", in: context)
        return boards.sorted { $0.created > $1.created }
    }

    static func myBoards(_ owner: Owner, in context: NSManagedObjectContext) -> [Board] {
        allBoards(context).filter { $0.ownerID == owner.id }
    }

    static func families(_ context: NSManagedObjectContext) -> [Family] {
        let families: [Family] = fetch("Family", in: context)
        return families.sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }

    /// The card shown on the main tab: my newest one that isn't archived.
    static func current(in boards: [Board], owner: Owner) -> Board? {
        boards.filter { !$0.isArchived && $0.ownerID == owner.id && !$0.isManaged && !$0.isMirror }
            .max { ($0.year, $0.created) < ($1.year, $1.created) }
    }

    // MARK: Inserting

    private static func insert<T: NSManagedObject>(_ entity: String, near store: NSPersistentStore?, in context: NSManagedObjectContext) -> T {
        let object = NSEntityDescription.insertNewObject(forEntityName: entity, into: context) as! T
        if let store, context.persistentStoreCoordinator?.persistentStores.contains(store) == true {
            context.assign(object, to: store)
        }
        return object
    }

    @discardableResult
    static func createBoard(year: Int, owner: Owner, from squares: [SquareState]? = nil,
                            family: Family? = nil, forName: String? = nil, in persistence: Persistence) -> Board {
        let context = persistence.context
        let store = family.map { persistence.store(of: $0) } ?? persistence.privateStore
        let board: Board = insert("Board", near: store, in: context)
        board.uuid = UUID()
        board.year = Int64(year)
        board.createdAt = Date()
        board.ownerID = owner.id
        board.ownerName = owner.name
        let managedName = Clean.text(forName ?? "", max: 40)
        board.forName = managedName
        board.avatar = managedName.isEmpty ? owner.avatar : nil
        board.avatarColor = managedName.isEmpty ? owner.color : ""
        board.family = family
        let seed = squares ?? Array(repeating: SquareState(), count: BingoRules.squareCount)
        for (i, sq) in seed.prefix(BingoRules.squareCount).enumerated() {
            let g: Goal = insert("Goal", near: store, in: context)
            g.uuid = UUID()
            g.square = Int64(i)
            g.title = sq.title
            g.categoryRaw = sq.category.id
            g.statusRaw = sq.status.rawValue
            g.completedAt = sq.status == .completed ? Date() : nil
            g.updatedAt = Date()
            g.board = board
        }
        save(context)
        return board
    }

    static func goal(at square: Int, on board: Board, in persistence: Persistence) -> Goal {
        if let g = board.squares[square] { return g }
        let g: Goal = insert("Goal", near: persistence.store(of: board), in: persistence.context)
        g.uuid = UUID()
        g.square = Int64(square)
        g.updatedAt = Date()
        g.board = board
        save(persistence.context)
        return g
    }

    static func fillWithIdeas(_ board: Board, in persistence: Persistence) {
        var rng = SystemRandomNumberGenerator()
        let before = board.snapshot
        let filled = GoalIdeas.fill(before, using: &rng)
        for (i, sq) in filled.enumerated() where !before[i].hasGoal && sq.hasGoal {
            let g = goal(at: i, on: board, in: persistence)
            g.titleText = sq.title
            g.categoryID = sq.category.id
        }
        save(persistence.context)
    }

    static func addEntry(note: String, photos: [Data] = [], to goal: Goal, in persistence: Persistence) {
        let store = persistence.store(of: goal)
        let entry: LogEntry = insert("LogEntry", near: store, in: persistence.context)
        entry.uuid = UUID()
        entry.note = Clean.text(note, max: Limits.noteChars, multiline: true)
        entry.timestamp = Date()
        entry.goal = goal
        for (i, data) in photos.prefix(Limits.photosPerEntry).enumerated() {
            guard let encoded = ImageTools.encode(data) else { continue }
            let p: EntryPhoto = insert("EntryPhoto", near: store, in: persistence.context)
            p.uuid = UUID()
            p.photo = encoded.photo
            p.thumbnail = encoded.thumbnail
            p.order = Int64(i)
            p.entry = entry
        }
        goal.updatedAt = Date()
        save(persistence.context)
    }

    // MARK: Reactions

    static let reactionEmoji = ["🎉", "❤️", "👏", "🔥", "😮"]

    /// Adds my reaction to a goal or a progress note, or removes it if I already
    /// reacted with that emoji. Any single emoji is allowed.
    static func toggleReaction(_ emoji: String, on goal: Goal, entry: LogEntry? = nil, by owner: Owner, in persistence: Persistence) {
        guard Emoji.isSingle(emoji) else { return }
        let existingList = entry?.allReactions ?? goal.allReactions.filter { $0.entry == nil }
        if let existing = existingList.first(where: { $0.memberID == owner.id && $0.emoji == emoji }) {
            persistence.context.delete(existing)
        } else {
            let r: Reaction = insert("Reaction", near: persistence.store(of: goal), in: persistence.context)
            r.uuid = UUID()
            r.emoji = emoji
            r.memberID = owner.id
            r.memberName = owner.name
            r.createdAt = Date()
            if let entry { r.entry = entry } else { r.goal = goal }
        }
        save(persistence.context)
    }

    // MARK: Lifecycle

    static func archive(_ board: Board, in context: NSManagedObjectContext) {
        board.archivedAt = Date()
        save(context)
    }

    static func unarchive(_ board: Board, in context: NSManagedObjectContext) {
        board.archivedAt = nil
        save(context)
    }

    /// Archives the card and starts the next one in the same place (solo or
    /// family), optionally carrying over goals that weren't finished.
    @discardableResult
    static func rollOver(_ board: Board, toYear year: Int, carryUnfinished: Bool, owner: Owner, in persistence: Persistence) -> Board {
        let squares = carryUnfinished ? YearRollover.carryOver(board.snapshot) : nil
        board.archivedAt = Date()
        let next = createBoard(year: year, owner: owner, from: squares, family: board.family,
                               forName: board.forName, in: persistence)
        // Follow the old card into every other group it was shown in.
        for m in mirrors(of: board, in: persistence.context) {
            if let family = m.family { addMirror(of: next, to: family, in: persistence) }
        }
        syncMirrors(of: board, in: persistence)
        return next
    }

    static func delete(_ object: NSManagedObject, in context: NSManagedObjectContext) {
        if let board = object as? Board, !board.isMirror {
            for m in mirrors(of: board, in: context) { context.delete(m) }
        }
        context.delete(object)
        save(context)
    }

    static func deleteMyCards(_ owner: Owner, in context: NSManagedObjectContext) {
        for b in myBoards(owner, in: context) { context.delete(b) }
        save(context)
    }

    static func reassignOwner(from oldID: String, to owner: Owner, in persistence: Persistence) {
        let context = persistence.context
        for b in allBoards(context) where b.ownerID == oldID {
            b.ownerID = owner.id
        }
        let reactions: [Reaction] = fetch("Reaction", NSPredicate(format: "memberID == %@", oldID), in: context)
        for r in reactions { r.memberID = owner.id }
        save(context)
    }

    static func rename(_ owner: Owner, in context: NSManagedObjectContext) {
        for b in myBoards(owner, in: context) where b.ownerName != owner.name && !b.isManaged { b.ownerName = owner.name }
        save(context)
    }

    /// Copies my profile picture and color onto all my cards, so family sees it.
    static func updateProfile(_ owner: Owner, in context: NSManagedObjectContext) {
        for b in myBoards(owner, in: context) where !b.isManaged {
            if b.avatar != owner.avatar { b.avatar = owner.avatar }
            if b.avatarColor != owner.color { b.avatarColor = owner.color }
        }
        save(context)
    }

    // MARK: Families

    @discardableResult
    static func createFamily(named name: String, bringing board: Board?, in persistence: Persistence) -> Family {
        let family: Family = insert("Family", near: persistence.privateStore, in: persistence.context)
        family.uuid = UUID()
        family.name = Clean.text(name, max: Limits.boardTitleChars)
        family.createdAt = Date()
        saveCategories(CategoryInfo.defaults, for: family, in: persistence)
        if let board { join(board, to: family, in: persistence) }
        markHandled(family)
        return family
    }

    static func rename(_ family: Family, to name: String, in context: NSManagedObjectContext) {
        family.name = Clean.text(name, max: Limits.boardTitleChars)
        save(context)
    }

    /// Replaces a family's category list: updates by id, adds new ones, removes
    /// the rest. Goals pointing at a removed category show as "Other".
    static func saveCategories(_ list: [CategoryInfo], for family: Family, in persistence: Persistence) {
        let context = persistence.context
        let clean = CategoryRules.sanitized(list)
        var existing: [String: CategoryEntity] = [:]
        for c in family.categories ?? [] { existing[c.key ?? ""] = c }
        for (i, info) in clean.enumerated() {
            let c: CategoryEntity = existing.removeValue(forKey: info.id)
                ?? insert("Category", near: persistence.store(of: family), in: context)
            c.key = info.id
            c.name = info.name
            c.colorHex = info.colorHex
            c.symbol = info.symbol
            c.minimum = Int64(info.minimum)
            c.order = Int64(i)
            c.family = family
        }
        for leftover in existing.values { context.delete(leftover) }
        save(context)
    }

    /// Puts my card into a family. Objects can't span stores, so a card going
    /// into a family someone else shared with me is copied there and the
    /// private original removed.
    @discardableResult
    static func join(_ board: Board, to family: Family, in persistence: Persistence) -> Board {
        let target = persistence.store(of: family)
        // With iCloud on, objects already uploaded can't simply be re-pointed at a
        // shared family (they'd stay in their old zone and split the card across
        // two zones), so the card is re-created next to the family instead.
        if persistence.store(of: board) == target && persistence.cloudKit == nil {
            board.family = family
            save(persistence.context)
            return board
        }
        let copy = deepCopy(board, into: target, in: persistence.context)
        copy.family = family
        persistence.context.delete(board)
        save(persistence.context)
        return copy
    }

    /// Takes my card back out of a family, as a private solo card.
    @discardableResult
    static func leave(_ board: Board, in persistence: Persistence) -> Board? {
        if board.isMirror {
            delete(board, in: persistence.context)
            return nil
        }
        if persistence.store(of: board) == persistence.privateStore && persistence.cloudKit == nil {
            board.family = nil
            save(persistence.context)
            return board
        }
        let copy = deepCopy(board, into: persistence.privateStore, in: persistence.context)
        persistence.context.delete(board)
        save(persistence.context)
        return copy
    }

    private static func deepCopy(_ board: Board, into store: NSPersistentStore?, in context: NSManagedObjectContext) -> Board {
        let b: Board = insert("Board", near: store, in: context)
        b.uuid = board.uuid ?? UUID()
        b.year = board.year
        b.title = board.title
        b.createdAt = board.createdAt
        b.archivedAt = board.archivedAt
        b.ownerID = board.ownerID
        b.ownerName = board.ownerName
        b.avatar = board.avatar
        b.avatarColor = board.avatarColor
        b.forName = board.forName
        b.mirrorOf = board.mirrorOf
        for g in board.goals ?? [] {
            let ng: Goal = insert("Goal", near: store, in: context)
            ng.uuid = UUID()
            ng.square = g.square
            ng.title = g.title
            ng.notes = g.notes
            ng.categoryRaw = g.categoryRaw
            ng.statusRaw = g.statusRaw
            ng.updatedAt = g.updatedAt
            ng.completedAt = g.completedAt
            ng.board = b
            for r in (g.reactions ?? []) where r.entry == nil {
                copyReaction(r, to: ng, entry: nil, store: store, in: context)
            }
            for e in g.entries ?? [] {
                let ne: LogEntry = insert("LogEntry", near: store, in: context)
                ne.uuid = e.uuid ?? UUID()
                ne.note = e.note
                ne.timestamp = e.timestamp
                ne.photo = e.photo
                ne.thumbnail = e.thumbnail
                ne.goal = ng
                for p in e.photos ?? [] {
                    let np: EntryPhoto = insert("EntryPhoto", near: store, in: context)
                    np.uuid = UUID()
                    np.photo = p.photo
                    np.thumbnail = p.thumbnail
                    np.order = p.order
                    np.entry = ne
                }
                for r in e.reactions ?? [] {
                    copyReaction(r, to: nil, entry: ne, store: store, in: context)
                }
            }
        }
        return b
    }

    private static func copyReaction(_ r: Reaction, to goal: Goal?, entry: LogEntry?, store: NSPersistentStore?,
                                     in context: NSManagedObjectContext) {
        let nr: Reaction = insert("Reaction", near: store, in: context)
        nr.uuid = r.uuid ?? UUID()
        nr.emoji = r.emoji
        nr.memberID = r.memberID
        nr.memberName = r.memberName
        nr.createdAt = r.createdAt
        if let entry { nr.entry = entry } else { nr.goal = goal }
    }

    /// Finds cards whose pieces ended up in different iCloud zones (which stops
    /// sync with "object graph corruption") and re-creates them in one piece,
    /// next to their family. Only touches cards in my own (private) store.
    @discardableResult
    static func repairZones(in persistence: Persistence) -> Int {
        guard persistence.cloudKit != nil else { return 0 }
        let context = persistence.context
        var fixed = 0
        for board in allBoards(context) where persistence.store(of: board) == persistence.privateStore {
            guard let boardZone = persistence.zone(of: board) else { continue }
            var zones: Set<CKRecordZone.ID> = [boardZone]
            if let family = board.family, let z = persistence.zone(of: family) { zones.insert(z) }
            for g in board.goals ?? [] {
                if let z = persistence.zone(of: g) { zones.insert(z) }
                for e in g.entries ?? [] {
                    if let z = persistence.zone(of: e) { zones.insert(z) }
                    for p in e.photos ?? [] { if let z = persistence.zone(of: p) { zones.insert(z) } }
                    for r in e.reactions ?? [] { if let z = persistence.zone(of: r) { zones.insert(z) } }
                }
                for r in g.reactions ?? [] { if let z = persistence.zone(of: r) { zones.insert(z) } }
            }
            guard zones.count > 1 else { continue }
            let copy = deepCopy(board, into: persistence.store(of: board), in: context)
            copy.family = board.family
            context.delete(board)
            fixed += 1
        }
        if fixed > 0 {
            save(context)
            SyncLog.shared.add("Repaired \(fixed) card\(fixed == 1 ? "" : "s") split across iCloud zones", ok: true)
        }
        return fixed
    }

    // MARK: Joining by default

    private static let handledKey = "autojoin.handledFamilies"

    /// Families I've already been placed in (or chose to leave), so taking my
    /// card out isn't undone the next time this runs.
    static func markHandled(_ family: Family) {
        guard let id = family.uuid?.uuidString else { return }
        var set = Set(UserDefaults.standard.stringArray(forKey: handledKey) ?? [])
        set.insert(id)
        UserDefaults.standard.set(Array(set), forKey: handledKey)
    }

    /// Puts my current card into every family I'm in that doesn't have it yet,
    /// once per family: moved there if it's in no family, otherwise shown there
    /// as a copy.
    static func autoAddMyCard(_ owner: Owner, in persistence: Persistence) {
        let context = persistence.context
        let handled = Set(UserDefaults.standard.stringArray(forKey: handledKey) ?? [])
        let boards = allBoards(context)
        for family in families(context) {
            guard let id = family.uuid?.uuidString, !handled.contains(id) else { continue }
            let hasMine = boards.contains { $0.family == family && $0.ownerID == owner.id && !$0.isManaged && !$0.isArchived }
            if !hasMine, let mine = current(in: allBoards(context), owner: owner) {
                if let home = mine.family, home != family {
                    addMirror(of: mine, to: family, in: persistence)
                } else {
                    join(mine, to: family, in: persistence)
                }
            }
            markHandled(family)
        }
    }

    // MARK: One card in several groups

    static func mirrors(of source: Board, in context: NSManagedObjectContext) -> [Board] {
        guard let id = source.uuid?.uuidString else { return [] }
        return fetch("Board", NSPredicate(format: "mirrorOf == %@", id), in: context)
    }

    /// Shows my card in another group as a read-only copy that follows the original.
    @discardableResult
    static func addMirror(of source: Board, to family: Family, in persistence: Persistence) -> Board {
        let copy = deepCopy(source, into: persistence.store(of: family), in: persistence.context)
        copy.uuid = UUID()
        copy.mirrorOf = source.uuid?.uuidString
        copy.family = family
        save(persistence.context)
        return copy
    }

    /// Brings every copy of this card up to date with it. Only the owner's
    /// device does this; copies are never edited directly.
    static func syncMirrors(of source: Board, in persistence: Persistence) {
        guard !source.isMirror else { return }
        let list = mirrors(of: source, in: persistence.context)
        guard !list.isEmpty else { return }
        for m in list { syncMirror(m, from: source, in: persistence) }
        save(persistence.context)
    }

    static func syncAllMirrors(_ owner: Owner, in persistence: Persistence) {
        for b in allBoards(persistence.context) where b.ownerID == owner.id && !b.isMirror {
            syncMirrors(of: b, in: persistence)
        }
    }

    private static func syncMirror(_ m: Board, from s: Board, in persistence: Persistence) {
        func set<T: Equatable>(_ current: T, _ new: T, _ apply: () -> Void) { if current != new { apply() } }
        set(m.year, s.year) { m.year = s.year }
        set(m.title, s.title) { m.title = s.title }
        set(m.archivedAt, s.archivedAt) { m.archivedAt = s.archivedAt }
        set(m.ownerName, s.ownerName) { m.ownerName = s.ownerName }
        set(m.avatar, s.avatar) { m.avatar = s.avatar }
        set(m.avatarColor, s.avatarColor) { m.avatarColor = s.avatarColor }
        set(m.forName, s.forName) { m.forName = s.forName }

        let store = persistence.store(of: m)
        let context = persistence.context
        let source = s.squares
        let mirror = m.squares
        for i in 0..<BingoRules.squareCount {
            guard let sg = source[i] else {
                if let mg = mirror[i], !mg.isEmpty {
                    for e in mg.entries ?? [] { context.delete(e) }
                    mg.title = ""
                    mg.statusRaw = GoalStatus.notStarted.rawValue
                }
                continue
            }
            let mg: Goal = mirror[i] ?? {
                let g: Goal = insert("Goal", near: store, in: context)
                g.uuid = UUID()
                g.square = Int64(i)
                g.board = m
                return g
            }()
            set(mg.title, sg.title) { mg.title = sg.title }
            set(mg.notes, sg.notes) { mg.notes = sg.notes }
            set(mg.categoryRaw, sg.categoryRaw) { mg.categoryRaw = sg.categoryRaw }
            set(mg.statusRaw, sg.statusRaw) { mg.statusRaw = sg.statusRaw }
            set(mg.completedAt, sg.completedAt) { mg.completedAt = sg.completedAt }
            set(mg.updatedAt, sg.updatedAt) { mg.updatedAt = sg.updatedAt }

            var existing: [UUID: LogEntry] = [:]
            for e in mg.entries ?? [] { if let id = e.uuid { existing[id] = e } }
            for e in sg.entries ?? [] {
                guard let id = e.uuid else { continue }
                if let me = existing.removeValue(forKey: id) {
                    set(me.note, e.note) { me.note = e.note }
                    continue
                }
                let ne: LogEntry = insert("LogEntry", near: store, in: context)
                ne.uuid = id
                ne.note = e.note
                ne.timestamp = e.timestamp
                ne.photo = e.photo
                ne.thumbnail = e.thumbnail
                ne.goal = mg
                for p in e.photos ?? [] {
                    let np: EntryPhoto = insert("EntryPhoto", near: store, in: context)
                    np.uuid = UUID()
                    np.photo = p.photo
                    np.thumbnail = p.thumbnail
                    np.order = p.order
                    np.entry = ne
                }
            }
            for leftover in existing.values { context.delete(leftover) }
        }
    }

    static func save(_ context: NSManagedObjectContext) {
        guard context.hasChanges else { return }
        try? context.save()
    }

    // MARK: Backup

    /// Exports my cards only; other family members' cards are theirs.
    static func exportFile(_ owner: Owner, in context: NSManagedObjectContext) throws -> Data {
        let boards = myBoards(owner, in: context).filter { !$0.isMirror }.map { b in
            BackupFile.BoardDTO(
                id: b.uuid ?? UUID(), year: b.yearValue, title: b.title ?? "", createdAt: b.created,
                archivedAt: b.archivedAt,
                goals: b.squares.compactMap { $0 }.filter { !$0.isEmpty }.map { g in
                    BackupFile.GoalDTO(
                        id: g.uuid ?? UUID(), square: g.squareIndex, title: g.titleText, notes: g.notesText,
                        category: g.categoryID, status: g.status.rawValue, updatedAt: g.lastChanged,
                        completedAt: g.completedAt,
                        entries: g.sortedEntries.map {
                            BackupFile.EntryDTO(id: $0.uuid ?? UUID(), note: $0.noteText, timestamp: $0.time,
                                                photo: $0.allPhotos.first?.photo)
                        }
                    )
                }
            )
        }
        return try BackupFile(exportedAt: Date(), boards: boards).encoded()
    }

    /// Adds cards from a backup as my private cards. Cards already here (same id)
    /// are skipped, so importing the same file twice doesn't duplicate anything.
    @discardableResult
    static func importBoards(_ dtos: [BackupFile.BoardDTO], owner: Owner, in persistence: Persistence) -> Int {
        let context = persistence.context
        let existing = Set(allBoards(context).compactMap(\.uuid))
        let store = persistence.privateStore
        var added = 0
        for dto in dtos where !existing.contains(dto.id) {
            let board: Board = insert("Board", near: store, in: context)
            board.uuid = dto.id
            board.year = Int64(dto.year)
            board.title = dto.title
            board.createdAt = dto.createdAt
            board.archivedAt = dto.archivedAt
            board.ownerID = owner.id
            board.ownerName = owner.name
            board.avatar = owner.avatar
            board.avatarColor = owner.color
            for gd in dto.goals {
                let g: Goal = insert("Goal", near: store, in: context)
                g.uuid = gd.id
                g.square = Int64(gd.square)
                g.title = gd.title
                g.notes = gd.notes
                g.categoryRaw = gd.category
                g.statusRaw = gd.status
                g.completedAt = gd.completedAt
                g.updatedAt = gd.updatedAt
                g.board = board
                for ed in gd.entries {
                    let encoded = ed.photo.flatMap(ImageTools.encode)
                    let e: LogEntry = insert("LogEntry", near: store, in: context)
                    e.uuid = ed.id
                    e.note = ed.note
                    e.timestamp = ed.timestamp
                    e.photo = encoded?.photo
                    e.thumbnail = encoded?.thumbnail
                    e.goal = g
                }
            }
            added += 1
        }
        save(context)
        return added
    }
}

extension WidgetSnapshot {
    init<S: Sequence>(board: Board, goals: S) where S.Element == Goal {
        self.init(title: board.displayTitle, year: board.yearValue, squares: board.snapshot(using: goals))
    }
}
