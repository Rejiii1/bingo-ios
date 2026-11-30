import SwiftUI

/// Edit a family's categories: name, color, icon, and the minimum number of
/// squares every card should give each one.
struct CategoryEditorView: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var family: Family
    @State private var list: [CategoryInfo] = []
    @State private var loaded = false
    @State private var editing: CategoryInfo?

    private var total: Int { CategoryRules.totalMinimum(list) }

    var body: some View {
        List {
            Section {
                ForEach(list) { cat in
                    Button { editing = cat } label: {
                        HStack(spacing: 12) {
                            Image(systemName: cat.symbol)
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(Theme.color(for: cat), in: RoundedRectangle(cornerRadius: 7))
                            Text(cat.name).foregroundStyle(.primary)
                            Spacer()
                            if cat.minimum > 0 {
                                Text("min \(cat.minimum)").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { list.remove(atOffsets: $0) }
                .onMove { list.move(fromOffsets: $0, toOffset: $1) }
                if list.count < Limits.categories {
                    Button {
                        let new = CategoryInfo(id: UUID().uuidString, name: "New category",
                                               colorHex: CategoryInfo.palette[list.count % CategoryInfo.palette.count],
                                               symbol: "star.fill")
                        list.append(new)
                        editing = new
                    } label: {
                        Label("Add category", systemImage: "plus.circle.fill")
                    }
                }
            } footer: {
                Text("Minimums apply to everyone's card in this family: \(total) of \(BingoRules.squareCount) squares are spoken for. Goals in a deleted category show as Other.")
                    .foregroundStyle(total > BingoRules.squareCount ? Theme.red : .secondary)
            }
        }
        .pageBackground()
        .navigationTitle("Categories")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    BoardStore.saveCategories(list, for: family, in: persistence)
                    dismiss()
                }
                .disabled(list.isEmpty || total > BingoRules.squareCount)
            }
        }
        .onAppear {
            guard !loaded else { return }
            list = family.categoryInfos
            loaded = true
        }
        .sheet(item: $editing) { cat in
            CategoryDetail(category: cat, otherMinimums: total - cat.minimum) { updated in
                if let i = list.firstIndex(where: { $0.id == updated.id }) { list[i] = updated }
            }
        }
    }
}

private struct CategoryDetail: View {
    @Environment(\.dismiss) private var dismiss
    @State var category: CategoryInfo
    let otherMinimums: Int
    let onSave: (CategoryInfo) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Category name", text: $category.name)
                }
                Section {
                    Stepper(value: $category.minimum, in: 0...max(0, BingoRules.squareCount - otherMinimums)) {
                        Text(category.minimum == 0 ? "No minimum" : "At least \(category.minimum) per card")
                    }
                } header: {
                    Text("Minimum")
                } footer: {
                    Text("How many squares on each card should be in this category.")
                }
                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(CategoryInfo.palette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hexString: hex))
                                .frame(width: 34, height: 34)
                                .overlay(Circle().stroke(Color.primary, lineWidth: category.colorHex == hex ? 3 : 0))
                                .onTapGesture { category.colorHex = hex }
                                .accessibilityAddTraits(category.colorHex == hex ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(CategoryInfo.symbols, id: \.self) { symbol in
                            Image(systemName: symbol)
                                .frame(width: 36, height: 36)
                                .foregroundStyle(category.symbol == symbol ? .white : Theme.color(for: category))
                                .background(category.symbol == symbol ? Theme.color(for: category) : Color(.tertiarySystemFill),
                                            in: RoundedRectangle(cornerRadius: 8))
                                .onTapGesture { category.symbol = symbol }
                                .accessibilityLabel(symbol)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(category.name.isEmpty ? "Category" : category.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onSave(category)
                        dismiss()
                    }
                    .disabled(category.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
