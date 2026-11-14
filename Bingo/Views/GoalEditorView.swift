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
                    GoalForm(goal: goal, editable: editable, showsReactions: board.family != nil)
                } else {
                    ContentUnavailableView("Empty square", systemImage: "square.dashed")
                }
            }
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
        .onDisappear { BoardStore.save(persistence.context) }
    }
}

private struct GoalForm: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @ObservedObject var goal: Goal
    let editable: Bool
    let showsReactions: Bool

    @State private var showIdeas = false
    @State private var addingEntry = false
    @State private var viewing: LogEntry?
    @State private var confirmClear = false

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
                Picker("Category", selection: $goal.category) {
                    ForEach(GoalCategory.allCases) { c in
                        Label(c.label, systemImage: c.symbol).tag(c)
                    }
                }
                .disabled(!editable)
            }

            Section("Status") {
                Picker("Status", selection: $goal.status) {
                    ForEach(GoalStatus.allCases) { s in Text(s.label).tag(s) }
                }
                .pickerStyle(.segmented)
                .disabled(!editable || goal.isEmpty)
                if let done = goal.completedAt {
                    LabeledContent("Finished", value: done.formatted(date: .abbreviated, time: .omitted))
                }
            }

            if showsReactions && !goal.isEmpty {
                Section("Reactions") {
                    ReactionBar(goal: goal)
                }
            }

            Section("Notes") {
                TextField("Plans, places, who's coming along", text: $goal.notesText, axis: .vertical)
                    .lineLimit(3...8)
                    .disabled(!editable)
            }

            Section {
                if editable && !goal.isEmpty {
                    Button { addingEntry = true } label: { Label("Add progress or a photo", systemImage: "plus.circle") }
                }
                ForEach(goal.sortedEntries, id: \.objectID) { entry in
                    EntryRow(entry: entry)
                        .contentShape(Rectangle())
                        .onTapGesture { if entry.photo != nil { viewing = entry } }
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
                goal.category = idea.category
            }
        }
        .sheet(isPresented: $addingEntry) { AddEntryView(goal: goal) }
        .sheet(item: $viewing) { entry in PhotoView(entry: entry) }
        .confirmationDialog("Clear this square?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear goal, notes and photos", role: .destructive) {
                for e in goal.entries ?? [] { persistence.context.delete(e) }
                for r in goal.reactions ?? [] { persistence.context.delete(r) }
                goal.titleText = ""
                goal.notesText = ""
                goal.status = .notStarted
                goal.category = .other
                BoardStore.save(persistence.context)
            }
        }
    }
}

struct ReactionBar: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @ObservedObject var goal: Goal

    var body: some View {
        let reactions = goal.allReactions
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(BoardStore.reactionEmoji, id: \.self) { emoji in
                    let count = reactions.filter { $0.emoji == emoji }.count
                    let mine = reactions.contains { $0.emoji == emoji && $0.memberID == identity.userID }
                    Button {
                        BoardStore.toggleReaction(emoji, on: goal, by: identity.owner, in: persistence)
                    } label: {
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
            }
            let names = Array(Set(reactions.compactMap(\.memberName))).sorted()
            if !names.isEmpty {
                Text(names.joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct EntryRow: View {
    @ObservedObject var entry: LogEntry

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let data = entry.thumbnail, let ui = UIImage(data: data) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 4) {
                if !entry.noteText.isEmpty { Text(entry.noteText) }
                Text(entry.time.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct PhotoView: View {
    @Environment(\.dismiss) private var dismiss
    let entry: LogEntry

    var body: some View {
        NavigationStack {
            Group {
                if let data = entry.photo, let ui = UIImage(data: data) {
                    let image = Image(uiImage: ui)
                    image.resizable().scaledToFit()
                        .toolbar {
                            ToolbarItem(placement: .primaryAction) {
                                ShareLink(item: image, preview: SharePreview("Photo", image: image))
                            }
                        }
                } else {
                    ContentUnavailableView("Photo not downloaded yet", systemImage: "icloud.and.arrow.down")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }
}

struct AddEntryView: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    let goal: Goal

    @State private var note = ""
    @State private var pick: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var loadingPhoto = false
    @State private var finishes = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What happened?", text: $note, axis: .vertical)
                        .lineLimit(3...8)
                }
                Section {
                    PhotosPicker(selection: $pick, matching: .images) {
                        Label(photoData == nil ? "Add a photo" : "Change photo", systemImage: "photo")
                    }
                    if loadingPhoto {
                        ProgressView()
                    } else if let photoData, let ui = UIImage(data: photoData) {
                        Image(uiImage: ui)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                if goal.status != .completed {
                    Section {
                        Toggle("This finishes the goal", isOn: $finishes)
                    }
                }
            }
            .navigationTitle("Add progress")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        BoardStore.addEntry(note: note, photo: photoData, to: goal, in: persistence)
                        if finishes { goal.status = .completed }
                        BoardStore.save(persistence.context)
                        dismiss()
                    }
                    .disabled(loadingPhoto || (note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photoData == nil && !finishes))
                }
            }
            .onChange(of: pick) { _, item in
                guard let item else { return }
                loadingPhoto = true
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    photoData = data
                    loadingPhoto = false
                }
            }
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
