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
        _text = State(initialValue: entry.amount.foodInput)
        _time = State(initialValue: entry.loggedAt)
    }

    var body: some View {
        SpindleForm {
            if let food {
                FoodAmountSection(food: food, lastAmount: nil, text: $text, submit: submit)
            }
            Section {
                DatePicker("Eaten", selection: $time, in: ...max(latest, entry.loggedAt))
                Button("Delete", role: .destructive, action: remove)
                    .accessibilityIdentifier(AccessibilityID.foodDelete)
            }
            if let problem {
                Text(problem).foregroundStyle(SpindlePalette.ink)
            }
        }
        .navigationTitle(entry.foodName)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            FoodButton(title: "Save", isDisabled: isSaving || (text.foodNumber ?? 0) <= 0, action: submit)
                .accessibilityIdentifier(AccessibilityID.foodSave)
        }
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

    private func submit() {
        guard let amount = text.foodNumber, amount > 0, !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await save(entry.changing(amount: amount, loggedAt: time))
            } catch {
                problem = "Could not save it. Nothing changed."
            }
            isSaving = false
        }
    }
}
