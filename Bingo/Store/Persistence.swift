import Foundation
import SwiftData

enum Persistence {
    enum Mode: Equatable { case iCloud, localOnly, inMemory }

    /// Opens the store with iCloud sync to the user's private database. If the
    /// user isn't signed in to iCloud or CloudKit setup fails, it uses the same
    /// on-device store without sync, so the app still works. Both modes share one
    /// store file, so signing in later starts syncing what's already there.
    static func makeContainer(inMemory: Bool = false) -> (ModelContainer, Mode) {
        let schema = Schema(BingoSchema.models)
        let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if inMemory || isTesting {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            return (try! ModelContainer(for: schema, configurations: config), .inMemory)
        }
        if let id = Bundle.main.object(forInfoDictionaryKey: "CloudKitContainerIdentifier") as? String,
           !id.isEmpty, !id.contains("$("),
           FileManager.default.ubiquityIdentityToken != nil {
            let config = ModelConfiguration(schema: schema, cloudKitDatabase: .private(id))
            if let c = try? ModelContainer(for: schema, configurations: config) { return (c, .iCloud) }
        }
        let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        do {
            return (try ModelContainer(for: schema, configurations: local), .localOnly)
        } catch {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            return (try! ModelContainer(for: schema, configurations: config), .inMemory)
        }
    }
}
