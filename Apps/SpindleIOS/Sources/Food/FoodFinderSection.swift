import SpindleDomain
import SpindleSync
import SpindleVision
import SwiftUI

/// Camera, search and recent foods: every way to pick a food, used for the day and for a dish.
struct FoodFinderSection<Chosen: View>: View {
    @Bindable var finder: FoodFinder
    let health: HealthStore
    @Binding var path: [FoodRoute]
    let purpose: FoodPurpose
    let ask: (String) -> Void
    var addAgain: ((Food, Double) -> Void)?
    /// What was picked so far, between the search field and the recent foods.
    @ViewBuilder var chosen: Chosen

    @State private var cameraPaused = false
    @FocusState private var isTyping: Bool

    var body: some View {
        Section {
            if !finder.isSearching, !isTyping {
                BarcodeCamera(isPaused: $cameraPaused) { code in
                    Task { await open(finder.food(for: code, saved: health.food(barcode: code.digits))) }
                }
                .frame(height: 180)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .accessibilityIdentifier(AccessibilityID.foodCamera)
            }
            FoodScanOutcome(
                finder: finder,
                open: open,
                add: { path.append(.editor($0, purpose)) },
                search: { finder.clear(); isTyping = true }
            )
            searchField
            if !finder.isSearching {
                otherWays
            }
        }
        if finder.isSearching {
            FoodResults(finder: finder, saved: health.foods, open: open, ask: ask) {
                path.append(.editor(FoodEditorStart(name: $0), purpose))
            }
        } else {
            chosen
            FoodRecents(recents: Array(health.recentFoods.prefix(6)), open: open, addAgain: addAgain)
        }
    }

    private func open(_ food: Food?) {
        if let food {
            // Otherwise the keyboard is back, over the food just added, when the amount screen closes.
            isTyping = false
            path.append(.amount(food, purpose))
        }
    }

    // MARK: - Search

    private var searchField: some View {
        HStack(spacing: SpindleSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(SpindlePalette.inkMuted)
                .accessibilityHidden(true)
            TextField("Search by name", text: $finder.query)
                .focused($isTyping)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier(AccessibilityID.foodSearch)
            if finder.isSearching || isTyping {
                Button("Clear search", systemImage: "xmark.circle.fill") {
                    finder.query = ""
                    isTyping = false
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(SpindlePalette.inkMuted)
                .buttonStyle(SpindleTextButtonStyle())
            }
        }
        .frame(minHeight: 44)
    }

    private var otherWays: some View {
        ScrollView(.horizontal) {
            HStack {
                if purpose == .log {
                    Button(health.dishIngredients.isEmpty ? "Cook a dish" : "Continue dish") {
                        path.append(.dish)
                    }
                    .accessibilityIdentifier(AccessibilityID.foodCook)
                }
                Button("Type it in") { path.append(.editor(FoodEditorStart(), purpose)) }
                    .accessibilityIdentifier(AccessibilityID.foodTypeIn)
                Button("Ask Clew") { ask("Estimate and log this food: ") }
                    .accessibilityIdentifier(AccessibilityID.foodAsk)
            }
            .buttonStyle(SpindleSecondaryButtonStyle())
        }
        .scrollIndicators(.hidden)
    }
}
