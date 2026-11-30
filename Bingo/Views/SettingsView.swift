import CoreData
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @State private var nameText = ""

    @State private var exportDoc: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var message: String?
    @State private var confirmDeleteAll = false
    @State private var avatarPick: PhotosPickerItem?
    @AppStorage(Appearance.key) private var appearance = Appearance.system.rawValue
    @ObservedObject private var notifications = FamilyNotifications.shared

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        AvatarView(name: nameText.isEmpty ? "Me" : nameText, photo: identity.avatar,
                                   colorHex: identity.avatarColor, size: 56)
                        TextField("Your name", text: $nameText)
                            .textContentType(.givenName)
                            .onSubmit(saveName)
                    }
                    PhotosPicker(selection: $avatarPick, matching: .images) {
                        Label(identity.avatar == nil ? "Add a profile photo" : "Change profile photo", systemImage: "camera")
                    }
                    if identity.avatar != nil {
                        Button("Remove photo", role: .destructive) { setAvatar(nil) }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(CategoryInfo.palette, id: \.self) { hex in
                                Circle()
                                    .fill(Color(hexString: hex))
                                    .frame(width: 30, height: 30)
                                    .overlay(Circle().stroke(Color.primary, lineWidth: identity.avatarColor == hex ? 3 : 0))
                                    .onTapGesture { setColor(identity.avatarColor == hex ? "" : hex) }
                                    .accessibilityLabel("Color \(hex)")
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("You")
                } footer: {
                    Text("Your name, photo and color show to your family next to your card and reactions. The color is used when there's no photo.")
                }

                Section {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { a in Text(a.label).tag(a.rawValue) }
                    }
                    Toggle("Notify me when family finishes a goal", isOn: Binding(
                        get: { notifications.enabled },
                        set: { on in Task { await notifications.setEnabled(on) } }
                    ))
                } header: {
                    Text("App")
                } footer: {
                    if notifications.denied {
                        Text("Notifications are turned off for this app in the Settings app.")
                    }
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
                        importing = true
                    } label: { Label("Import backup", systemImage: "square.and.arrow.down") }
                } header: {
                    Text("Backup")
                } footer: {
                    Text("A backup is one file with all your cards and photos. Importing never overwrites cards you already have.")
                }

                Section {
                    Link(destination: AppLinks.support) {
                        Label("Help & support", systemImage: "questionmark.circle")
                    }
                    Link(destination: AppLinks.privacy) {
                        Label("Privacy policy", systemImage: "hand.raised")
                    }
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
            .pageBackground()
            .navigationTitle("Settings")
            .onAppear { nameText = identity.displayName }
            .onDisappear(perform: saveName)
            .onChange(of: avatarPick) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let small = ImageTools.avatar(data) {
                        setAvatar(small)
                    } else {
                        message = "Couldn't use that photo."
                    }
                    avatarPick = nil
                }
            }
            .fileExporter(
                isPresented: $exporting,
                document: exportDoc,
                contentType: .json,
                defaultFilename: "bucket-list-bingo-backup-\(Date().formatted(.iso8601.year().month().day()))"
            ) { result in
                if case .failure = result { message = "Couldn't save the backup." }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                handleImport(result)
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

    private func setAvatar(_ data: Data?) {
        identity.avatar = data
        BoardStore.updateProfile(identity.owner, in: persistence.context)
    }

    private func setColor(_ hex: String) {
        identity.avatarColor = hex
        BoardStore.updateProfile(identity.owner, in: persistence.context)
    }

    private func handleImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            message = "Couldn't read that file."
            return
        }
        do {
            let file = try BackupFile.decode(data)
            let added = BoardStore.importBoards(file.boards, owner: identity.owner, in: persistence)
            message = added == 0 ? "Those cards are already here." : "Imported \(added) card\(added == 1 ? "" : "s")."
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? "Couldn't import that file."
        }
    }

    /// Demo screenshots run in memory but should look like a normal iCloud setup.
    private var shownMode: Persistence.Mode { DemoData.isOn ? .iCloud : persistence.mode }

    private var syncTitle: String {
        switch shownMode {
        case .iCloud: "Syncing with iCloud"
        case .localOnly: "On this iPhone only"
        case .inMemory: "Storage unavailable"
        }
    }

    private var syncSymbol: String {
        switch shownMode {
        case .iCloud: "checkmark.icloud"
        case .localOnly: "iphone"
        case .inMemory: "exclamationmark.triangle"
        }
    }

    private var syncDetail: String {
        switch shownMode {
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

enum AppLinks {
    static let support = URL(string: "https://rejiii1.github.io/bingo-ios/support.html")!
    static let privacy = URL(string: "https://rejiii1.github.io/bingo-ios/privacy.html")!
}
