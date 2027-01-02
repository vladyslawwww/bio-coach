import SpindleDomain
import SwiftUI

/// Changes the amount or time of something already logged.
struct FoodCorrectionView: View {
    let entry: FoodEntry
    /// The food as it is now, for its portions.
    let saved: Food?
    let latest: Date
    let save: (FoodEntry) async throws -> Void
    let remove: () -> Void

    private let initialText: String
    @State private var text: String
    @State private var time: Date
    @State private var problem: String?
    @State private var isSaving = false

    init(
        entry: FoodEntry,
        saved: Food?,
        latest: Date,
        save: @escaping (FoodEntry) async throws -> Void,
        remove: @escaping () -> Void
    ) {
        self.entry = entry
        self.saved = saved
        self.latest = latest
        self.save = save
        self.remove = remove
        let shown = entry.amount.foodInput
        initialText = shown
        _text = State(initialValue: shown)
        _time = State(initialValue: entry.loggedAt)
    }

    var body: some View {
        SpindleForm {
            if let food {
                FoodAmountSection(food: food, lastAmount: nil, text: $text, submit: submit)
            }
            Section {
                DatePicker("Eaten", selection: $time, in: ...max(latest, entry.loggedAt))
                Button("Delete", role: .destructive, action: delete)
                    .disabled(isSaving)
                    .accessibilityIdentifier(AccessibilityID.foodDelete)
            }
        }
        .navigationTitle(entry.foodName)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            FoodButton(title: "Save", isDisabled: isSaving || amount == nil, problem: problem, action: submit)
                .accessibilityIdentifier(AccessibilityID.foodSave)
        }
    }

    private var amount: Double? {
        text.foodAmount(in: entry.unit)
    }

    /// The numbers it was logged with, and the portions the food has today.
    private var food: Food? {
        do {
            let logged = try entry.food()
            return try Food(
                id: logged.id,
                name: logged.name,
                unit: logged.unit,
                facts: logged.facts,
                portions: saved?.unit == logged.unit ? saved?.portions ?? [] : [],
                origin: saved?.origin ?? .manual,
                estimateMargin: logged.estimateMargin
            )
        } catch {
            return nil
        }
    }

    private func delete() {
        guard !isSaving else { return }
        isSaving = true
        remove()
    }

    private func submit() {
        guard let amount, !isSaving else { return }
        let finalAmount = text == initialText ? entry.amount : amount
        isSaving = true
        problem = nil
        Task {
            do {
                try await save(entry.changing(amount: finalAmount, loggedAt: time))
            } catch {
                problem = "Could not save it. Nothing changed."
                isSaving = false
            }
        }
    }
}
