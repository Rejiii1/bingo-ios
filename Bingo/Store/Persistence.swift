import CloudKit
import CoreData
import Foundation

/// Owns the Core Data stack. With iCloud: a private store (my cards, and
/// families I own) and a shared store (families others shared with me), both
/// mirrored by NSPersistentCloudKitContainer. Without iCloud: one local store at
/// the same path, so signing in later starts syncing what's there.
final class Persistence {
    enum Mode: Equatable { case iCloud, localOnly, inMemory }

    let container: NSPersistentContainer
    let mode: Mode
    private(set) var privateStore: NSPersistentStore?
    private(set) var sharedStore: NSPersistentStore?
    let cloudKitContainerID: String?

    var context: NSManagedObjectContext { container.viewContext }
    var cloudKit: NSPersistentCloudKitContainer? { mode == .iCloud ? container as? NSPersistentCloudKitContainer : nil }
    var canShare: Bool { cloudKit != nil && sharedStore != nil }

    static let shared = Persistence()

    init(inMemory: Bool = false) {
        let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let id = Bundle.main.object(forInfoDictionaryKey: "CloudKitContainerIdentifier") as? String
        let validID = (id?.isEmpty == false && id?.contains("$(") == false) ? id : nil

        if inMemory || isTesting || DemoData.isOn {
            let c = NSPersistentContainer(name: "Bingo", managedObjectModel: CoreDataModel.model)
            let d = NSPersistentStoreDescription()
            d.type = NSInMemoryStoreType
            c.persistentStoreDescriptions = [d]
            c.loadPersistentStores { _, _ in }
            container = c
            mode = .inMemory
            cloudKitContainerID = nil
            privateStore = c.persistentStoreCoordinator.persistentStores.first
            Persistence.configure(c.viewContext)
            return
        }

        let dir = Persistence.storeDirectory()
        if let validID, FileManager.default.ubiquityIdentityToken != nil {
            let c = NSPersistentCloudKitContainer(name: "Bingo", managedObjectModel: CoreDataModel.model)
            let priv = Persistence.description(dir.appendingPathComponent("private.sqlite"))
            let privOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: validID)
            privOptions.databaseScope = .private
            priv.cloudKitContainerOptions = privOptions
            let shared = Persistence.description(dir.appendingPathComponent("shared.sqlite"))
            let sharedOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: validID)
            sharedOptions.databaseScope = .shared
            shared.cloudKitContainerOptions = sharedOptions
            c.persistentStoreDescriptions = [priv, shared]
            var failed = false
            c.loadPersistentStores { _, error in if error != nil { failed = true } }
            if !failed {
                container = c
                mode = .iCloud
                cloudKitContainerID = validID
                privateStore = c.persistentStoreCoordinator.persistentStore(for: priv.url!)
                sharedStore = c.persistentStoreCoordinator.persistentStore(for: shared.url!)
                SyncLog.shared.start(c, sharedStoreID: sharedStore?.identifier, containerID: validID)
                Persistence.initializeSchemaIfDevelopment(c)
                Persistence.configure(c.viewContext)
                return
            }
        }

        let c = NSPersistentContainer(name: "Bingo", managedObjectModel: CoreDataModel.model)
        let local = Persistence.description(dir.appendingPathComponent("private.sqlite"))
        c.persistentStoreDescriptions = [local]
        var failed = false
        c.loadPersistentStores { _, error in if error != nil { failed = true } }
        if failed {
            let d = NSPersistentStoreDescription()
            d.type = NSInMemoryStoreType
            c.persistentStoreDescriptions = [d]
            c.loadPersistentStores { _, _ in }
            mode = .inMemory
        } else {
            mode = .localOnly
        }
        container = c
        cloudKitContainerID = nil
        privateStore = c.persistentStoreCoordinator.persistentStores.first
        Persistence.configure(c.viewContext)
    }

    static var cloudKitEnvironment: String {
        Bundle.main.object(forInfoDictionaryKey: "CloudKitEnvironment") as? String ?? "Production"
    }

    /// In a Development-environment build, pushes every record type and field to
    /// CloudKit once so the schema can be deployed to Production from the
    /// CloudKit Console. Never runs in Production builds.
    private static func initializeSchemaIfDevelopment(_ container: NSPersistentCloudKitContainer) {
        guard cloudKitEnvironment == "Development" else { return }
        let key = "cloudkit.schemaInitialized"
        guard !UserDefaults.standard.bool(forKey: key) else {
            SyncLog.shared.add("Schema upload (done earlier)", ok: true)
            return
        }
        guard let id = container.persistentStoreDescriptions.first?.cloudKitContainerOptions?.containerIdentifier else { return }
        // A separate, throwaway container with only a private-database store:
        // schema initialization can't run against the shared database, and
        // shouldn't race the app's own mirroring.
        DispatchQueue.global(qos: .utility).async {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("schema-init-\(UUID().uuidString).sqlite")
            let c = NSPersistentCloudKitContainer(name: "SchemaInit", managedObjectModel: CoreDataModel.model)
            let d = NSPersistentStoreDescription(url: url)
            d.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            let options = NSPersistentCloudKitContainerOptions(containerIdentifier: id)
            options.databaseScope = .private
            d.cloudKitContainerOptions = options
            d.shouldAddStoreAsynchronously = false
            c.persistentStoreDescriptions = [d]
            var loadError: Error?
            c.loadPersistentStores { _, error in loadError = error }
            if let loadError {
                SyncLog.shared.add("Schema upload (setup)", ok: false, error: loadError)
                return
            }
            do {
                try c.initializeCloudKitSchema(options: [])
                UserDefaults.standard.set(true, forKey: key)
                SyncLog.shared.add("Schema upload", ok: true)
            } catch {
                SyncLog.shared.add("Schema upload", ok: false, error: error)
            }
            for store in c.persistentStoreCoordinator.persistentStores {
                try? c.persistentStoreCoordinator.remove(store)
            }
            try? FileManager.default.removeItem(at: url)
        }
    }

    private static func storeDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Bingo", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func description(_ url: URL) -> NSPersistentStoreDescription {
        let d = NSPersistentStoreDescription(url: url)
        d.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        d.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        d.setOption(FileProtectionType.completeUntilFirstUserAuthentication as NSObject, forKey: NSPersistentStoreFileProtectionKey)
        return d
    }

    private static func configure(_ context: NSManagedObjectContext) {
        context.automaticallyMergesChangesFromParent = true
        context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }

    // MARK: Stores

    func store(of object: NSManagedObject) -> NSPersistentStore? {
        object.objectID.persistentStore ?? privateStore
    }

    /// The iCloud zone an object lives in, once it has been uploaded.
    func zone(of object: NSManagedObject) -> CKRecordZone.ID? {
        guard let cloudKit, !object.objectID.isTemporaryID else { return nil }
        return cloudKit.recordID(for: object.objectID)?.zoneID
    }

    func isInSharedStore(_ object: NSManagedObject) -> Bool {
        guard let sharedStore else { return false }
        return object.objectID.persistentStore == sharedStore
    }

    // MARK: Sharing

    func existingShare(for family: Family) -> CKShare? {
        guard let cloudKit, !family.objectID.isTemporaryID else { return nil }
        return (try? cloudKit.fetchShares(matching: [family.objectID]))?[family.objectID]
    }

    func share(_ family: Family) async throws -> (CKShare, CKContainer) {
        guard let cloudKit else { throw CocoaError(.featureUnsupported) }
        if let existing = existingShare(for: family), let id = cloudKitContainerID {
            return (existing, CKContainer(identifier: id))
        }
        let (_, share, ckContainer) = try await cloudKit.share([family], to: nil)
        share[CKShare.SystemFieldKey.title] = family.displayName as CKRecordValue
        share.publicPermission = .none
        return (share, ckContainer)
    }

    func accept(_ metadata: CKShare.Metadata) {
        guard let cloudKit, let sharedStore else { return }
        cloudKit.acceptShareInvitations(from: [metadata], into: sharedStore) { _, _ in }
    }

    /// Keeps the invite's title in step with the family's name. Only the
    /// family's creator can change the share.
    @MainActor
    func updateShareTitle(for family: Family) async {
        guard !isInSharedStore(family), let id = cloudKitContainerID,
              let share = existingShare(for: family) else { return }
        let name = family.displayName
        guard (share[CKShare.SystemFieldKey.title] as? String) != name else { return }
        share[CKShare.SystemFieldKey.title] = name as CKRecordValue
        do {
            let result = try await CKContainer(identifier: id).privateCloudDatabase
                .modifyRecords(saving: [share], deleting: [], savePolicy: .changedKeys)
            if case .success(let record) = result.saveResults[share.recordID], let saved = record as? CKShare {
                persistUpdated(saved, for: family)
            }
            SyncLog.shared.add("Invite renamed", ok: true)
        } catch {
            SyncLog.shared.add("Invite rename", ok: false, error: error)
        }
    }

    func persistUpdated(_ share: CKShare, for family: Family) {
        guard let cloudKit, let target = store(of: family) else { return }
        cloudKit.persistUpdatedShare(share, in: target) { _, _ in }
    }

    /// Called when sharing stops. A participant who leaves drops the family's
    /// local copy; the owner keeps everything as private data.
    func stoppedSharing(_ share: CKShare, for family: Family) {
        guard let cloudKit, let sharedStore, isInSharedStore(family) else { return }
        cloudKit.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: sharedStore) { _, _ in }
    }
}
