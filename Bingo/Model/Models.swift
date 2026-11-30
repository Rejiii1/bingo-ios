import CoreData
import Foundation

// Core Data + NSPersistentCloudKitContainer, so a family can be shared with
// CKShare out of the box. CloudKit rules: every attribute optional or defaulted,
// every relationship optional with an inverse, no unique constraints. Adding
// attributes/entities is fine later; renaming or removing breaks sync.

@objc(Family)
final class Family: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var name: String?
    @NSManaged var createdAt: Date?
    @NSManaged var boards: Set<Board>?
    @NSManaged var categories: Set<CategoryEntity>?

    /// The family's categories in order, or the built-in set if none exist yet.
    var categoryInfos: [CategoryInfo] {
        let list = (categories ?? []).sorted { ($0.order, $0.name ?? "") < ($1.order, $1.name ?? "") }.map(\.info)
        return list.isEmpty ? CategoryInfo.defaults : list
    }

    var displayName: String { (name ?? "").isEmpty ? "Our Family" : (name ?? "") }
    var allBoards: [Board] { Array(boards ?? []) }
}

@objc(Board)
final class Board: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var year: Int64
    @NSManaged var title: String?
    @NSManaged var createdAt: Date?
    @NSManaged var archivedAt: Date?
    @NSManaged var ownerID: String?
    @NSManaged var ownerName: String?
    @NSManaged var avatar: Data?
    @NSManaged var avatarColor: String?
    /// Set when this is a card someone keeps for a family member without a
    /// phone (a child, say): the name shown on it. Empty for a person's own card.
    @NSManaged var forName: String?
    /// Set on a copy of someone's card shown in a second group: the uuid of
    /// the card it mirrors. The owner's device keeps the copy in step.
    @NSManaged var mirrorOf: String?
    @NSManaged var goals: Set<Goal>?
    @NSManaged var family: Family?

    var isArchived: Bool { archivedAt != nil }
    var yearValue: Int { Int(year) }
    var created: Date { createdAt ?? .distantPast }
    var displayTitle: String { (title ?? "").isEmpty ? "\(year) Bingo" : (title ?? "") }
    var isManaged: Bool { !(forName ?? "").isEmpty }
    var isMirror: Bool { !(mirrorOf ?? "").isEmpty }
    var ownerDisplayName: String {
        if isManaged { return forName ?? "" }
        return (ownerName ?? "").isEmpty ? "Someone" : (ownerName ?? "")
    }

    var categoryInfos: [CategoryInfo] { family?.categoryInfos ?? CategoryInfo.defaults }
    var squares: [Goal?] { Board.squares(from: goals ?? []) }
    var snapshot: [SquareState] { snapshot(using: goals ?? []) }

    func snapshot<S: Sequence>(using goals: S) -> [SquareState] where S.Element == Goal {
        Board.snapshot(from: goals, categories: categoryInfos)
    }

    /// One goal per square. If sync ever produces two for the same square, the
    /// most recently updated wins.
    static func squares<S: Sequence>(from goals: S) -> [Goal?] where S.Element == Goal {
        var out = [Goal?](repeating: nil, count: BingoRules.squareCount)
        for g in goals where (0..<BingoRules.squareCount).contains(g.squareIndex) {
            if let existing = out[g.squareIndex], existing.lastChanged >= g.lastChanged { continue }
            out[g.squareIndex] = g
        }
        return out
    }

    static func snapshot<S: Sequence>(from goals: S, categories: [CategoryInfo]) -> [SquareState] where S.Element == Goal {
        squares(from: goals).map { g in
            guard let g else { return SquareState() }
            return SquareState(title: g.titleText, status: g.status, category: CategoryInfo.resolve(g.categoryRaw, in: categories))
        }
    }
}

@objc(Goal)
final class Goal: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var square: Int64
    @NSManaged var title: String?
    @NSManaged var notes: String?
    @NSManaged var categoryRaw: String?
    @NSManaged var statusRaw: String?
    @NSManaged var updatedAt: Date?
    @NSManaged var completedAt: Date?
    @NSManaged var board: Board?
    @NSManaged var entries: Set<LogEntry>?
    @NSManaged var reactions: Set<Reaction>?

    var squareIndex: Int { Int(square) }
    var lastChanged: Date { updatedAt ?? .distantPast }

    var titleText: String {
        get { title ?? "" }
        set { title = newValue; updatedAt = Date() }
    }

    var notesText: String {
        get { notes ?? "" }
        set { notes = newValue; updatedAt = Date() }
    }

    var status: GoalStatus {
        get { GoalStatus(rawValue: statusRaw ?? "") ?? .notStarted }
        set {
            statusRaw = newValue.rawValue
            completedAt = newValue == .completed ? (completedAt ?? Date()) : nil
            updatedAt = Date()
        }
    }

    var categoryID: String {
        get { categoryRaw ?? GoalCategory.other.rawValue }
        set { categoryRaw = newValue; updatedAt = Date() }
    }

    var isEmpty: Bool { titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var sortedEntries: [LogEntry] {
        (entries ?? []).sorted { ($0.timestamp ?? .distantPast) > ($1.timestamp ?? .distantPast) }
    }

    var allReactions: [Reaction] {
        (reactions ?? []).sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }
}

/// A progress note on a goal, optionally with one photo. Photos are re-encoded
/// before they get here (no EXIF/GPS) and sync to iCloud as assets.
@objc(LogEntry)
final class LogEntry: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var note: String?
    @NSManaged var timestamp: Date?
    @NSManaged var photo: Data?
    @NSManaged var thumbnail: Data?
    @NSManaged var goal: Goal?
    @NSManaged var photos: Set<EntryPhoto>?
    @NSManaged var reactions: Set<Reaction>?

    struct Picture: Identifiable {
        let id: NSManagedObjectID
        let photo: Data?
        let thumbnail: Data?
    }

    /// All photos on this note: the original single photo plus any added since.
    var allPhotos: [Picture] {
        var out: [Picture] = []
        if thumbnail != nil || photo != nil { out.append(Picture(id: objectID, photo: photo, thumbnail: thumbnail)) }
        for p in (photos ?? []).sorted(by: { $0.order < $1.order }) {
            out.append(Picture(id: p.objectID, photo: p.photo, thumbnail: p.thumbnail))
        }
        return out
    }

    var allReactions: [Reaction] {
        (reactions ?? []).sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }

    var noteText: String { note ?? "" }
    var time: Date { timestamp ?? .distantPast }
}

/// One person's emoji on a goal. Separate records, so two people reacting at
/// once never conflict.
@objc(Reaction)
final class Reaction: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var emoji: String?
    @NSManaged var memberID: String?
    @NSManaged var memberName: String?
    @NSManaged var createdAt: Date?
    @NSManaged var goal: Goal?
    @NSManaged var entry: LogEntry?
}

/// An extra photo on a progress note.
@objc(EntryPhoto)
final class EntryPhoto: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var photo: Data?
    @NSManaged var thumbnail: Data?
    @NSManaged var order: Int64
    @NSManaged var entry: LogEntry?
}

/// A family's category: name, look, and how many squares each card should
/// give it. `key` is the id goals point at.
@objc(CategoryEntity)
final class CategoryEntity: NSManagedObject {
    @NSManaged var key: String?
    @NSManaged var name: String?
    @NSManaged var colorHex: String?
    @NSManaged var symbol: String?
    @NSManaged var minimum: Int64
    @NSManaged var order: Int64
    @NSManaged var family: Family?

    var info: CategoryInfo {
        CategoryInfo(id: key ?? "", name: (name ?? "").isEmpty ? "Category" : (name ?? ""),
                     colorHex: colorHex ?? GoalCategory.other.hex, symbol: symbol ?? "star.fill", minimum: Int(minimum))
    }
}

enum CoreDataModel {
    /// Built in code (no .xcdatamodeld to keep in sync with XcodeGen). One shared
    /// instance, so every container in the process uses the same entities.
    static let model: NSManagedObjectModel = {
        func attr(_ name: String, _ type: NSAttributeType, default value: Any? = nil, external: Bool = false) -> NSAttributeDescription {
            let a = NSAttributeDescription()
            a.name = name
            a.attributeType = type
            a.isOptional = true
            a.defaultValue = value
            a.allowsExternalBinaryDataStorage = external
            return a
        }
        func entity(_ name: String, _ cls: AnyClass, _ attrs: [NSAttributeDescription]) -> NSEntityDescription {
            let e = NSEntityDescription()
            e.name = name
            e.managedObjectClassName = NSStringFromClass(cls)
            e.properties = attrs
            return e
        }
        func relate(_ a: NSEntityDescription, _ aName: String, toMany aMany: Bool, _ aRule: NSDeleteRule,
                    _ b: NSEntityDescription, _ bName: String, toMany bMany: Bool, _ bRule: NSDeleteRule) {
            let ra = NSRelationshipDescription()
            ra.name = aName
            ra.destinationEntity = b
            ra.minCount = 0
            ra.maxCount = aMany ? 0 : 1
            ra.isOptional = true
            ra.deleteRule = aRule
            let rb = NSRelationshipDescription()
            rb.name = bName
            rb.destinationEntity = a
            rb.minCount = 0
            rb.maxCount = bMany ? 0 : 1
            rb.isOptional = true
            rb.deleteRule = bRule
            ra.inverseRelationship = rb
            rb.inverseRelationship = ra
            a.properties.append(ra)
            b.properties.append(rb)
        }

        let family = entity("Family", Family.self, [
            attr("uuid", .UUIDAttributeType),
            attr("name", .stringAttributeType, default: ""),
            attr("createdAt", .dateAttributeType),
        ])
        let board = entity("Board", Board.self, [
            attr("uuid", .UUIDAttributeType),
            attr("year", .integer64AttributeType, default: 0),
            attr("title", .stringAttributeType, default: ""),
            attr("createdAt", .dateAttributeType),
            attr("archivedAt", .dateAttributeType),
            attr("ownerID", .stringAttributeType, default: ""),
            attr("ownerName", .stringAttributeType, default: ""),
            attr("avatar", .binaryDataAttributeType, external: true),
            attr("avatarColor", .stringAttributeType, default: ""),
            attr("forName", .stringAttributeType, default: ""),
            attr("mirrorOf", .stringAttributeType, default: ""),
        ])
        let goal = entity("Goal", Goal.self, [
            attr("uuid", .UUIDAttributeType),
            attr("square", .integer64AttributeType, default: 0),
            attr("title", .stringAttributeType, default: ""),
            attr("notes", .stringAttributeType, default: ""),
            attr("categoryRaw", .stringAttributeType, default: GoalCategory.other.rawValue),
            attr("statusRaw", .stringAttributeType, default: GoalStatus.notStarted.rawValue),
            attr("updatedAt", .dateAttributeType),
            attr("completedAt", .dateAttributeType),
        ])
        let entry = entity("LogEntry", LogEntry.self, [
            attr("uuid", .UUIDAttributeType),
            attr("note", .stringAttributeType, default: ""),
            attr("timestamp", .dateAttributeType),
            attr("photo", .binaryDataAttributeType, external: true),
            attr("thumbnail", .binaryDataAttributeType, external: true),
        ])
        let reaction = entity("Reaction", Reaction.self, [
            attr("uuid", .UUIDAttributeType),
            attr("emoji", .stringAttributeType, default: ""),
            attr("memberID", .stringAttributeType, default: ""),
            attr("memberName", .stringAttributeType, default: ""),
            attr("createdAt", .dateAttributeType),
        ])

        let photo = entity("EntryPhoto", EntryPhoto.self, [
            attr("uuid", .UUIDAttributeType),
            attr("photo", .binaryDataAttributeType, external: true),
            attr("thumbnail", .binaryDataAttributeType, external: true),
            attr("order", .integer64AttributeType, default: 0),
        ])
        let category = entity("Category", CategoryEntity.self, [
            attr("key", .stringAttributeType, default: ""),
            attr("name", .stringAttributeType, default: ""),
            attr("colorHex", .stringAttributeType, default: ""),
            attr("symbol", .stringAttributeType, default: ""),
            attr("minimum", .integer64AttributeType, default: 0),
            attr("order", .integer64AttributeType, default: 0),
        ])

        relate(family, "categories", toMany: true, .cascadeDeleteRule, category, "family", toMany: false, .nullifyDeleteRule)
        relate(entry, "photos", toMany: true, .cascadeDeleteRule, photo, "entry", toMany: false, .nullifyDeleteRule)
        relate(entry, "reactions", toMany: true, .cascadeDeleteRule, reaction, "entry", toMany: false, .nullifyDeleteRule)
        relate(family, "boards", toMany: true, .cascadeDeleteRule, board, "family", toMany: false, .nullifyDeleteRule)
        relate(board, "goals", toMany: true, .cascadeDeleteRule, goal, "board", toMany: false, .nullifyDeleteRule)
        relate(goal, "entries", toMany: true, .cascadeDeleteRule, entry, "goal", toMany: false, .nullifyDeleteRule)
        relate(goal, "reactions", toMany: true, .cascadeDeleteRule, reaction, "goal", toMany: false, .nullifyDeleteRule)

        let model = NSManagedObjectModel()
        model.entities = [family, board, goal, entry, reaction, photo, category]
        return model
    }()
}

extension LogEntry: Identifiable {
    public var id: NSManagedObjectID { objectID }
}
