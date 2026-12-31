import SpindleDomain
import SwiftUI

struct CoachMemorySection: View {
    @ObservedObject var store: CoachHarnessStore
    @State private var editing: CoachMemoryNote?
    @State private var presented = false

    var body: some View {
        Section {
            if store.memories.isEmpty {
                Text("Add a goal, injury or preference for Coach to remember.")
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            ForEach(store.memories) { note in
                Button {
                    editing = note
                    presented = true
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.category.capitalized).font(.footnote.bold())
                            .foregroundStyle(SpindlePalette.inkMuted)
                        Text(note.content).foregroundStyle(SpindlePalette.ink)
                    }
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { Task { await store.deleteMemory(id: note.id) } }
                }
            }
        } header: {
            HStack {
                Text("Remembered context")
                Spacer()
                Button("Add", systemImage: "plus") {
                    editing = nil
                    presented = true
                }
            }
        }
        .sheet(isPresented: $presented) {
            CoachMemoryEditor(store: store, note: editing)
        }
    }
}

private struct CoachMemoryEditor: View {
    @ObservedObject var store: CoachHarnessStore
    let note: CoachMemoryNote?
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var category = "general"
    @State private var content = ""
    @State private var saving = false
    private let categories = ["goal", "injury", "equipment", "schedule", "preference", "general"]

    var body: some View {
        NavigationStack {
            SpindleForm {
                Picker("Category", selection: $category) {
                    ForEach(categories, id: \.self) { Text($0.capitalized).tag($0) }
                    if !categories.contains(category) {
                        Text(category.capitalized).tag(category)
                    }
                }
                TextField("What should Coach remember?", text: $content, axis: .vertical)
                    .lineLimit(3 ... 8).focused($focused)
                if let error = store.errorMessage {
                    Text(error).foregroundStyle(SpindlePalette.ink)
                }
            }
            .navigationTitle(note == nil ? "Add context" : "Edit context")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                category = note?.category ?? "general"
                content = note?.content ?? ""
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(saving || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }
                }
            }
        }
    }

    private func save() async {
        saving = true
        if let note {
            await store.updateMemory(note, category: category, content: content)
        } else {
            await store.addMemory(category: category, content: content)
        }
        saving = false
        if store.errorMessage == nil {
            dismiss()
        }
    }
}
