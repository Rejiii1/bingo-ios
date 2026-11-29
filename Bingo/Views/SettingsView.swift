import CoreData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @State private var nameText = ""

    @State private var exportDoc: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var importKind = ImportKind.backup
    @State private var legacyMembers: [LegacyImport.Member] = []
    @State private var choosingLegacy = false
    @State private var message: String?
    @State private var confirmDeleteAll = false

    enum ImportKind { case backup, legacy }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your name", text: $nameText)
                        .textContentType(.givenName)
                        .onSubmit(saveName)
                } header: {
                    Text("You")
                } footer: {
                    Text("Shown to your family next to your card and reactions.")
                }

                Section {
                    NavigationLink {
                        ArchiveView()
                    } label: {
                        Label("Past cards", systemImage: "archivebox")
                    }
                }

                Section {
                    Label(syncTitle, systemImage: syncSymbol)
                    if persistence.mode == .iCloud {
                        NavigationLink("Sync details") { SyncDetailsView() }
                    }
                } header: {
                    Text("Sync")
                } footer: {
                    Text(syncDetail)
                }

                Section {
                    Button {
                        do {
                            exportDoc = BackupDocument(data: try BoardStore.exportFile(identity.owner, in: persistence.context))
                            exporting = true
                        } catch {
                            message = "Couldn't create the backup."
                        }
                    } label: { Label("Export backup", systemImage: "square.and.arrow.up") }
                    Button {
                        importKind = .backup
                        importing = true
                    } label: { Label("Import backup", systemImage: "square.and.arrow.down") }
                } header: {
                    Text("Backup")
                } footer: {
                    Text("A backup is one file with all your cards and photos. Importing never overwrites cards you already have.")
                }

                Section {
                    Button {
                        importKind = .legacy
                        importing = true
                    } label: { Label("Import from the web version", systemImage: "globe") }
                } footer: {
                    Text("Choose the JSON export from the web version of Bucket List Bingo. Goals, statuses and notes come across; photos stay on the web version.")
                }

                Section {
                    LabeledContent("Accounts", value: "None")
                    LabeledContent("Ads and analytics", value: "None")
                    LabeledContent("Version", value: version)
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Your cards live on this iPhone and in your own iCloud. The app has no server and never sees your data.")
                }

                Section {
                    Button("Delete all my cards", role: .destructive) { confirmDeleteAll = true }
                }
            }
            .navigationTitle("Settings")
            .onAppear { nameText = identity.displayName }
            .onDisappear(perform: saveName)
            .fileExporter(
                isPresented: $exporting,
                document: exportDoc,
                contentType: .json,
                defaultFilename: "goal-bingo-backup-\(Date().formatted(.iso8601.year().month().day()))"
            ) { result in
                if case .failure = result { message = "Couldn't save the backup." }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                handleImport(result)
            }
            .confirmationDialog("Which card is yours?", isPresented: $choosingLegacy, titleVisibility: .visible) {
                ForEach(legacyMembers) { m in
                    Button("\(m.name) (\(m.board.goals.count) goals)") {
                        let added = BoardStore.importBoards([m.board], owner: identity.owner, in: persistence)
                        message = added > 0 ? "Imported \(m.name)'s card." : "That card is already here."
                    }
                }
            } message: {
                Text("The web version holds a card for each person. Pick the one to bring to this iPhone.")
            }
            .confirmationDialog("Delete all your cards?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) {
                    BoardStore.deleteMyCards(identity.owner, in: persistence.context)
                    message = "All cards deleted."
                }
            } message: {
                Text("This removes all cards and photos from this iPhone and from your iCloud. Export a backup first if you might want them.")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func saveName() {
        let clean = Clean.text(nameText, max: 40)
        guard clean != identity.displayName else { return }
        identity.displayName = clean
        BoardStore.rename(identity.owner, in: persistence.context)
    }

    private func handleImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            message = "Couldn't read that file."
            return
        }
        switch importKind {
        case .backup:
            do {
                let file = try BackupFile.decode(data)
                let added = BoardStore.importBoards(file.boards, owner: identity.owner, in: persistence)
                message = added == 0 ? "Those cards are already here." : "Imported \(added) card\(added == 1 ? "" : "s")."
            } catch {
                message = (error as? LocalizedError)?.errorDescription ?? "Couldn't import that file."
            }
        case .legacy:
            do {
                let year = Calendar.current.component(.year, from: Date())
                legacyMembers = try LegacyImport.members(from: data, year: year)
                choosingLegacy = true
            } catch {
                message = (error as? LocalizedError)?.errorDescription ?? "Couldn't import that file."
            }
        }
    }

    private var syncTitle: String {
        switch persistence.mode {
        case .iCloud: "Syncing with iCloud"
        case .localOnly: "On this iPhone only"
        case .inMemory: "Storage unavailable"
        }
    }

    private var syncSymbol: String {
        switch persistence.mode {
        case .iCloud: "checkmark.icloud"
        case .localOnly: "iphone"
        case .inMemory: "exclamationmark.triangle"
        }
    }

    private var syncDetail: String {
        switch persistence.mode {
        case .iCloud: "Your cards and photos sync to your other devices through your own iCloud account."
        case .localOnly: "Sign in to iCloud in the Settings app to sync your cards across devices."
        case .inMemory: "Changes won't be saved. Restart the app, and export a backup if this keeps happening."
        }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let d = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = d
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
