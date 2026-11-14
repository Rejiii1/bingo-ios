import PhotosUI
import SwiftData
import SwiftUI

struct GoalEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let board: Board
    let square: Int
    let editable: Bool
    @State private var goal: Goal?

    var body: some View {
        NavigationStack {
            Group {
                if let goal {
                    GoalForm(goal: goal, editable: editable)
                } else {
                    ContentUnavailableView("Empty square", systemImage: "square.dashed")
                }
            }
            .navigationTitle(editable ? "Square \(square + 1)" : board.displayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        BoardStore.save(context)
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            guard goal == nil else { return }
            goal = editable ? BoardStore.goal(at: square, on: board, in: context) : board.squares[square]
        }
    }
}

private struct GoalForm: View {
    @Environment(\.modelContext) private var context
    @Bindable var goal: Goal
    let editable: Bool

    @State private var showIdeas = false
    @State private var addingEntry = false
    @State private var viewing: LogEntry?
    @State private var confirmClear = false

    var body: some View {
        Form {
            Section("Goal") {
                TextField("What do you want to do?", text: $goal.title, axis: .vertical)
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

            Section("Notes") {
                TextField("Plans, places, who's coming along", text: $goal.notes, axis: .vertical)
                    .lineLimit(3...8)
                    .disabled(!editable)
            }

            Section {
                if editable && !goal.isEmpty {
                    Button { addingEntry = true } label: { Label("Add progress or a photo", systemImage: "plus.circle") }
                }
                ForEach(goal.sortedEntries) { entry in
                    EntryRow(entry: entry)
                        .contentShape(Rectangle())
                        .onTapGesture { if entry.photo != nil { viewing = entry } }
                        .swipeActions {
                            if editable {
                                Button(role: .destructive) {
                                    context.delete(entry)
                                    BoardStore.save(context)
                                } label: { Label("Delete", systemImage: "trash") }
                            }
                        }
                }
            } header: {
                Text("Progress")
            } footer: {
                if goal.sortedEntries.isEmpty {
                    Text("Log steps along the way. Photos stay in your iCloud and are stripped of location data.")
                }
            }

            if editable && !goal.isEmpty {
                Section {
                    Button("Clear this square", role: .destructive) { confirmClear = true }
                }
            }
        }
        .onChange(of: goal.title) { _, new in
            if new.count > Limits.titleChars { goal.title = String(new.prefix(Limits.titleChars)) }
            goal.updatedAt = Date()
        }
        .onChange(of: goal.notes) { _, new in
            if new.count > Limits.notesChars { goal.notes = String(new.prefix(Limits.notesChars)) }
            goal.updatedAt = Date()
        }
        .sheet(isPresented: $showIdeas) {
            IdeasView { idea in
                goal.title = idea.title
                goal.category = idea.category
            }
        }
        .sheet(isPresented: $addingEntry) { AddEntryView(goal: goal) }
        .sheet(item: $viewing) { entry in PhotoView(entry: entry) }
        .confirmationDialog("Clear this square?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear goal, notes and photos", role: .destructive) {
                for e in goal.entries ?? [] { context.delete(e) }
                goal.title = ""
                goal.notes = ""
                goal.status = .notStarted
                goal.category = .other
                BoardStore.save(context)
            }
        }
    }
}

private struct EntryRow: View {
    let entry: LogEntry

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
                if !entry.note.isEmpty { Text(entry.note) }
                Text(entry.timestamp.formatted(date: .abbreviated, time: .shortened))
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
    @Environment(\.modelContext) private var context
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
                        BoardStore.addEntry(note: note, photo: photoData, to: goal, in: context)
                        if finishes { goal.status = .completed }
                        BoardStore.save(context)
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
