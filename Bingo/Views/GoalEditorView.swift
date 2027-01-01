import CoreData
import PhotosUI
import SwiftUI

struct GoalEditorView: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    let board: Board
    let square: Int
    let editable: Bool
    @State private var goal: Goal?

    var body: some View {
        NavigationStack {
            Group {
                if let goal {
                    GoalForm(goal: goal, editable: editable, inFamily: board.family != nil,
                             categories: board.categoryInfos, snapshot: board.snapshot, ownerName: board.ownerDisplayName)
                } else {
                    ContentUnavailableView("Empty square", systemImage: "square.dashed")
                }
            }
            .pageBackground()
            .navigationTitle(editable ? "Square \(square + 1)" : board.displayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        BoardStore.save(persistence.context)
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            guard goal == nil else { return }
            goal = editable ? BoardStore.goal(at: square, on: board, in: persistence) : board.squares[square]
        }
        .onDisappear {
            BoardStore.save(persistence.context)
            if editable { BoardStore.syncMirrors(of: board, in: persistence) }
        }
    }
}

private struct PhotoSet: Identifiable {
    let id = UUID()
    let photos: [Data]
}

private struct GoalForm: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @ObservedObject var goal: Goal
    let editable: Bool
    let inFamily: Bool
    let categories: [CategoryInfo]
    let snapshot: [SquareState]
    let ownerName: String

    @State private var showIdeas = false
    @State private var addingEntry = false
    @State private var viewing: PhotoSet?
    @State private var confirmClear = false

    private var current: CategoryInfo { CategoryInfo.resolve(goal.categoryRaw, in: categories) }

    var body: some View {
        Form {
            Section("Goal") {
                TextField("What do you want to do?", text: $goal.titleText, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.headline)
                    .disabled(!editable)
                if editable {
                    Button { showIdeas = true } label: { Label("Browse ideas", systemImage: "lightbulb") }
                }
                Picker("Category", selection: $goal.categoryID) {
                    ForEach(pickerCategories) { c in
                        Label(categoryLabel(c), systemImage: c.symbol).tag(c.id)
                    }
                }
                .disabled(!editable)
            }

            Section("Status") {
                StatusPicker(status: $goal.status)
                    .disabled(!editable || goal.isEmpty)
                    .opacity(!editable || goal.isEmpty ? 0.5 : 1)
                if let done = goal.completedAt {
                    LabeledContent("Finished", value: done.formatted(date: .abbreviated, time: .omitted))
                }
                if goal.status == .completed && !goal.isEmpty {
                    ShareLink(item: shareText(note: nil)) {
                        Label("Share this win", systemImage: "square.and.arrow.up")
                    }
                }
            }

            if inFamily && !goal.isEmpty {
                Section("Reactions") {
                    ReactionBar(goal: goal, entry: nil)
                }
            }

            Section("Notes") {
                TextField("Plans, places, who's coming along", text: $goal.notesText, axis: .vertical)
                    .lineLimit(3...8)
                    .disabled(!editable)
            }

            Section {
                if editable && !goal.isEmpty {
                    Button { addingEntry = true } label: { Label("Add progress or photos", systemImage: "plus.circle") }
                }
                ForEach(goal.sortedEntries, id: \.objectID) { entry in
                    VStack(alignment: .leading, spacing: 8) {
                        EntryRow(entry: entry) { photos in viewing = PhotoSet(photos: photos) }
                        HStack {
                            if inFamily { ReactionBar(goal: goal, entry: entry, compact: true) }
                            Spacer()
                            ShareLink(item: shareText(note: entry.noteText)) {
                                Image(systemName: "square.and.arrow.up")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Share this update")
                        }
                    }
                    .swipeActions {
                        if editable {
                            Button(role: .destructive) {
                                BoardStore.delete(entry, in: persistence.context)
                            } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
            } header: {
                Text("Progress")
            } footer: {
                if goal.sortedEntries.isEmpty {
                    Text("Log steps along the way. Photos stay in iCloud and are stripped of location data.")
                }
            }

            if editable && !goal.isEmpty {
                Section {
                    Button("Clear this square", role: .destructive) { confirmClear = true }
                }
            }
        }
        .onChange(of: goal.titleText) { _, new in
            if new.count > Limits.titleChars { goal.titleText = String(new.prefix(Limits.titleChars)) }
        }
        .onChange(of: goal.notesText) { _, new in
            if new.count > Limits.notesChars { goal.notesText = String(new.prefix(Limits.notesChars)) }
        }
        .sheet(isPresented: $showIdeas) {
            IdeasView { idea in
                goal.titleText = idea.title
                let builtIn = CategoryInfo.builtIn(idea.category)
                goal.categoryID = categories.contains { $0.id == builtIn.id } ? builtIn.id : (categories.first?.id ?? builtIn.id)
            }
        }
        .sheet(isPresented: $addingEntry) { AddEntryView(goal: goal) }
        .sheet(item: $viewing) { set in PhotoPager(photos: set.photos) }
        .confirmationDialog("Clear this square?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear goal, notes and photos", role: .destructive) {
                for e in goal.entries ?? [] { persistence.context.delete(e) }
                for r in goal.reactions ?? [] { persistence.context.delete(r) }
                goal.titleText = ""
                goal.notesText = ""
                goal.status = .notStarted
                goal.categoryID = GoalCategory.other.rawValue
                BoardStore.save(persistence.context)
            }
        }
    }

    /// The family's categories, plus whatever this goal already uses if it's
    /// no longer in the list, so the picker always has a matching tag.
    private var pickerCategories: [CategoryInfo] {
        categories.contains { $0.id == current.id } ? categories : categories + [current]
    }

    private func categoryLabel(_ c: CategoryInfo) -> String {
        guard c.minimum > 0, editable else { return c.name }
        let have = snapshot.filter { $0.hasGoal && $0.category.id == c.id }.count
        return have >= c.minimum ? c.name : "\(c.name) (needs \(c.minimum - have) more)"
    }

    private func shareText(note: String?) -> String {
        let who = editable ? "I" : ownerName
        var text = goal.status == .completed && note == nil
            ? "🎉 \(who) finished \"\(goal.titleText)\" on Bucket List Bingo!"
            : "🎯 Progress on \"\(goal.titleText)\""
        if let note, !note.isEmpty { text += "\n\n\"\(note)\"" }
        return text + "\n\n— Bucket List Bingo"
    }
}

struct ReactionBar: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @ObservedObject var goal: Goal
    let entry: LogEntry?
    var compact = false
    @State private var customEmoji = ""
    @State private var askingCustom = false

    var body: some View {
        let reactions = entry?.allReactions ?? goal.allReactions.filter { $0.entry == nil }
        let used = Array(Set(reactions.compactMap(\.emoji))).sorted()
        let extra = used.filter { !BoardStore.reactionEmoji.contains($0) }
        let shown = compact ? used : BoardStore.reactionEmoji + extra
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(shown, id: \.self) { emoji in
                        chip(emoji, reactions: reactions)
                    }
                    Menu {
                        ForEach(BoardStore.reactionEmoji, id: \.self) { e in
                            Button(e) { toggle(e) }
                        }
                        Button("Other emoji…") { askingCustom = true }
                    } label: {
                        Image(systemName: "face.smiling")
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                    }
                    .accessibilityLabel("Add a reaction")
                }
            }
            if !compact {
                let names = Array(Set(reactions.compactMap(\.memberName))).sorted()
                if !names.isEmpty {
                    Text(names.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .alert("React with any emoji", isPresented: $askingCustom) {
            TextField("😀", text: $customEmoji)
            Button("Add") {
                toggle(customEmoji.trimmingCharacters(in: .whitespaces))
                customEmoji = ""
            }
            Button("Cancel", role: .cancel) { customEmoji = "" }
        }
    }

    private func chip(_ emoji: String, reactions: [Reaction]) -> some View {
        let count = reactions.filter { $0.emoji == emoji }.count
        let mine = reactions.contains { $0.emoji == emoji && $0.memberID == identity.userID }
        return Button { toggle(emoji) } label: {
            HStack(spacing: 3) {
                Text(emoji)
                if count > 0 { Text("\(count)").font(.caption.monospacedDigit()) }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(mine ? Theme.purple.opacity(0.2) : Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(emoji) \(count)\(mine ? ", including you" : "")")
    }

    private func toggle(_ emoji: String) {
        BoardStore.toggleReaction(emoji, on: goal, entry: entry, by: identity.owner, in: persistence)
    }
}

private struct EntryRow: View {
    @ObservedObject var entry: LogEntry
    let onOpen: ([Data]) -> Void

    var body: some View {
        let photos = entry.allPhotos
        VStack(alignment: .leading, spacing: 6) {
            if !entry.noteText.isEmpty { Text(entry.noteText) }
            if !photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(photos, id: \.id) { p in
                            if let data = p.thumbnail, let ui = UIImage(data: data) {
                                Button {
                                    onOpen(photos.compactMap { $0.photo ?? $0.thumbnail })
                                } label: {
                                    Image(uiImage: ui)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 64, height: 64)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
            Text(entry.time.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

/// Full-screen photos, swipe between them.
struct PhotoPager: View {
    @Environment(\.dismiss) private var dismiss
    let photos: [Data]

    var body: some View {
        NavigationStack {
            TabView {
                ForEach(Array(photos.enumerated()), id: \.offset) { _, data in
                    if let ui = UIImage(data: data) {
                        let image = Image(uiImage: ui)
                        image.resizable().scaledToFit()
                            .overlay(alignment: .bottomTrailing) {
                                ShareLink(item: image, preview: SharePreview("Photo", image: image)) {
                                    Image(systemName: "square.and.arrow.up")
                                        .padding(10)
                                        .background(.ultraThinMaterial, in: Circle())
                                }
                                .padding()
                            }
                    } else {
                        ContentUnavailableView("Photo not downloaded yet", systemImage: "icloud.and.arrow.down")
                    }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
            .background(Color.black.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }
}

/// A photo waiting to be saved with a progress note.
private struct DraftPhoto: Identifiable {
    let id = UUID()
    let data: Data
    let preview: UIImage

    /// Nil when the data isn't an image the app can save.
    init?(_ data: Data) {
        guard data.count <= Limits.photoInputBytes,
              let small = ImageTools.jpeg(data, maxPixels: Limits.thumbPixels, quality: 0.7),
              let preview = UIImage(data: small) else { return nil }
        self.data = data
        self.preview = preview
    }
}

struct AddEntryView: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    let goal: Goal

    @State private var note = ""
    @State private var picks: [PhotosPickerItem] = []
    @State private var photos: [DraftPhoto] = []
    @State private var loadingPhotos = false
    @State private var showCamera = false
    @State private var cameraDenied = false
    @State private var cameraUnavailable = false
    @Environment(\.openURL) private var openURL
    @State private var finishes = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What happened?", text: $note, axis: .vertical)
                        .lineLimit(3...8)
                }
                Section {
                    Group {
                        Button(action: openCamera) {
                            Label("Take photo", systemImage: "camera")
                        }
                        PhotosPicker(selection: $picks, maxSelectionCount: max(1, photosLeft), matching: .images) {
                            Label("Choose from library", systemImage: "photo.on.rectangle")
                        }
                    }
                    .disabled(loadingPhotos || photosLeft == 0)
                    if loadingPhotos || !photos.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(photos) { photo in thumbnail(photo) }
                                if loadingPhotos { ProgressView().frame(width: 90, height: 90) }
                            }
                        }
                    }
                } footer: {
                    Text("Up to \(Limits.photosPerEntry) photos.")
                }
                if goal.status != .completed {
                    Section {
                        Toggle("This finishes the goal", isOn: $finishes)
                    }
                }
            }
            .pageBackground()
            .navigationTitle("Add progress")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        BoardStore.addEntry(note: note, photos: photos.map(\.data), to: goal, in: persistence)
                        if finishes { goal.status = .completed }
                        BoardStore.save(persistence.context)
                        dismiss()
                    }
                    .disabled(loadingPhotos || (note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photos.isEmpty && !finishes))
                }
            }
            .onChange(of: picks) { _, items in
                guard !items.isEmpty else { return }
                picks = []
                add {
                    var loaded: [Data] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self) { loaded.append(data) }
                    }
                    return loaded
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { data in
                    showCamera = false
                    if let data { add { [data] } }
                }
                .ignoresSafeArea()
            }
            .alert("Camera access is off", isPresented: $cameraDenied) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("To take photos here, allow camera access for Bucket Bingo in the Settings app.")
            }
            .alert("Camera isn't available", isPresented: $cameraUnavailable) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("You can still choose a photo from your library.")
            }
        }
    }

    private var photosLeft: Int { max(0, Limits.photosPerEntry - photos.count) }

    private func thumbnail(_ photo: DraftPhoto) -> some View {
        Image(uiImage: photo.preview)
            .resizable()
            .scaledToFill()
            .frame(width: 90, height: 90)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityLabel("Photo")
            .overlay(alignment: .topTrailing) {
                Button {
                    withAnimation { photos.removeAll { $0.id == photo.id } }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.6))
                        .padding(4)
                        .contentShape(Rectangle())
                }
                // Borderless, so a tap elsewhere in the form row doesn't remove the photo.
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove photo")
            }
    }

    private func openCamera() {
        Task { @MainActor in
            switch await CameraAccess.request() {
            case .ready: showCamera = true
            case .denied: cameraDenied = true
            case .unavailable: cameraUnavailable = true
            }
        }
    }

    /// Adds photos after the ones already there, making previews off the main thread.
    private func add(_ load: @escaping () async -> [Data]) {
        loadingPhotos = true
        Task { @MainActor in
            let data = await load()
            let drafts = await Task.detached { data.compactMap { DraftPhoto($0) } }.value
            photos.append(contentsOf: drafts.prefix(photosLeft))
            loadingPhotos = false
        }
    }
}

struct IdeasView: View {
    @Environment(\.dismiss) private var dismiss
    var onPick: (GoalIdeas.Idea) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(GoalCategory.allCases.filter { !GoalIdeas.ideas(in: $0).isEmpty }) { cat in
                    Section {
                        ForEach(GoalIdeas.ideas(in: cat)) { idea in
                            Button(idea.title) {
                                onPick(idea)
                                dismiss()
                            }
                            .foregroundStyle(.primary)
                        }
                    } header: {
                        Label(cat.label, systemImage: cat.symbol)
                            .foregroundStyle(Theme.color(for: cat))
                    }
                }
            }
            .navigationTitle("Goal ideas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }
}

/// Four colored status buttons, like the web app's status chips.
struct StatusPicker: View {
    @Binding var status: GoalStatus

    var body: some View {
        HStack(spacing: 8) {
            ForEach(GoalStatus.allCases) { s in
                let selected = status == s
                let color = Theme.color(for: s)
                Button {
                    withAnimation(.spring(duration: 0.25)) { status = s }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: s == .notStarted ? "circle" : (s == .completed ? "checkmark" : (s == .inProgress ? "clock" : "xmark")))
                            .font(.system(size: 14, weight: .bold))
                        Text(s.label)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundStyle(selected ? Color.white : color)
                    .background(selected ? AnyShapeStyle(color.gradient) : AnyShapeStyle(color.opacity(0.1)),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selected ? Color.clear : color.opacity(0.35), lineWidth: 1))
                    .scaleEffect(selected ? 1.03 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .sensoryFeedback(.selection, trigger: status)
    }
}
