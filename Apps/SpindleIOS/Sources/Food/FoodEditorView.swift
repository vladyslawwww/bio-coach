import SpindleDomain
import SpindleVision
import SwiftUI

/// Types in a product once, or reads its nutrition table from a photo.
struct FoodEditorView: View {
    let start: FoodEditorStart
    let save: (Food) async throws -> Void
    /// Set for a saved food.
    let remove: (() -> Void)?

    @State private var draft: FoodEditorDraft
    @State private var beforeScan = FoodEditorDraft()
    @State private var problem: String?
    @State private var isSaving = false
    @FocusState private var focus: FoodEditorDraft.Needed?

    init(
        start: FoodEditorStart,
        save: @escaping (Food) async throws -> Void,
        remove: (() -> Void)? = nil
    ) {
        self.start = start
        self.save = save
        self.remove = remove
        _draft = State(initialValue: FoodEditorDraft(start))
    }

    var body: some View {
        SpindleForm {
            Section {
                TextField("Name", text: $draft.name)
                    .accessibilityLabel("Name")
                    .focused($focus, equals: .name)
                    .accessibilityIdentifier(AccessibilityID.foodName)
                LabelScanButton(title: "Scan nutrition") {
                    beforeScan = draft
                } onScan: { scan in
                    draft.fill(from: NutritionLabel(scan), unlessChangedSince: beforeScan)
                }
            } footer: {
                if let barcode = start.barcode {
                    Text("Barcode \(barcode) will open this product next time.")
                }
            }
            Section("Nutrition") {
                Picker("Numbers are for", selection: $draft.unit) {
                    Text("100 g").tag(FoodUnit.grams)
                    Text("100 ml").tag(FoodUnit.milliliters)
                    Text("1 serving").tag(FoodUnit.servings)
                }
                neededRow(.energy, $draft.energy)
                neededRow(.protein, $draft.protein)
                neededRow(.carbs, $draft.carbs)
                neededRow(.fat, $draft.fat)
                ForEach(FoodEditorDraft.optionalNutrients, id: \.self) { nutrient in
                    SpindleDecimalInputRow(
                        label: "\(nutrient.label) (\(nutrient.unit.rawValue))",
                        placeholder: "Optional",
                        text: Binding {
                            draft.nutrients[nutrient] ?? ""
                        } set: {
                            draft.nutrients[nutrient] = $0
                        }
                    )
                }
            }
            if draft.unit != .servings {
                Section {
                    SpindleDecimalInputRow(
                        label: "Whole pack (\(draft.unit.symbol))", placeholder: "Optional", text: $draft.pack
                    )
                }
            }
            if remove != nil {
                Section {
                    Button("Delete food", role: .destructive, action: delete)
                        .disabled(isSaving)
                        .accessibilityIdentifier(AccessibilityID.foodDeleteFood)
                }
            }
        }
        .navigationTitle(start.food == nil ? "New food" : "Edit food")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            FoodButton(title: buttonTitle, isDisabled: isSaving, problem: problem, action: next)
                .accessibilityIdentifier(AccessibilityID.foodSaveFood)
        }
    }

    private func neededRow(_ field: FoodEditorDraft.Needed, _ text: Binding<String>) -> some View {
        HStack {
            Text(field.rawValue).accessibilityHidden(true)
            Spacer()
            TextField("Needed", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($focus, equals: field)
                .accessibilityLabel(field.rawValue)
                .accessibilityIdentifier(AccessibilityID.foodNeededNumber)
        }
        .contentShape(Rectangle())
        .onTapGesture { focus = field }
    }

    private var buttonTitle: String {
        draft.firstMissing.map { "Next: \($0.rawValue)" } ?? "Save food"
    }

    private func next() {
        if let missing = draft.firstMissing {
            focus = missing
        } else {
            submit()
        }
    }

    private func delete() {
        guard !isSaving, let remove else { return }
        isSaving = true
        remove()
    }

    private func submit() {
        guard !isSaving else { return }
        focus = nil
        problem = draft.doubt(from: start)
        guard problem == nil else { return }
        isSaving = true
        Task {
            do {
                try await save(draft.food(from: start))
            } catch is DomainValidationError {
                problem = "Some of these numbers cannot be right. Check them against the pack."
                isSaving = false
            } catch {
                problem = "Could not save it. Nothing changed."
                isSaving = false
            }
        }
    }
}
