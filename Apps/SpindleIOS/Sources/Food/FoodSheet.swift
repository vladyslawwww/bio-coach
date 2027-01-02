import SpindleDomain
import SpindleVision
import SwiftUI

/// The day's food, with the camera ready: scan, type grams, next.
struct FoodSheet: View {
    @Bindable var health: HealthStore
    let ask: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State var path: [FoodRoute] = []
    @State var finder: FoodFinder
    /// Nil for today, so that food logged past midnight goes to the new day.
    @State var pastDay: Date?
    @State var notice: FoodNotice?
    @State var isAddingAgain = false
    @State var lastAddAgain: ContinuousClock.Instant?
    @State var listShield = 0
    @State var isListInteractive = true

    init(health: HealthStore, ask: @escaping (String) -> Void) {
        self.health = health
        self.ask = ask
        _finder = State(initialValue: FoodFinder(client: health.productLookup))
    }

    var body: some View {
        NavigationStack(path: $path) {
            SpindleList {
                if health.isFoodLogUnreadable {
                    unreadable
                } else {
                    log
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .bottom) {
                if let notice, !finder.isSearching {
                    FoodNoticeBar(notice: notice) { notice.undo.map(undo) } expire: { self.notice = nil }
                }
            }
            .allowsHitTesting(isListInteractive)
            .navigationTitle("Food")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.immediately)
            .toolbar {
                if !health.isFoodLogUnreadable {
                    ToolbarItem(placement: .topBarLeading) { moreMenu }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.foodDone)
                }
            }
            .navigationDestination(for: FoodRoute.self, destination: destination)
        }
        .task { await finder.loadReference() }
        .task(id: listShield) {
            guard !isListInteractive else { return }
            do {
                try await Task.sleep(for: .milliseconds(600))
            } catch {
                return
            }
            isListInteractive = true
        }
        .onChange(of: path) { old, new in
            finder.stopLookingUp()
            if old.count > new.count, new.isEmpty {
                shieldList()
            }
        }
    }

    /// Without storage nothing could be saved, so nothing is offered.
    private var unreadable: some View {
        Section {
            VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                Text("Your food log could not be opened")
                    .font(SpindleType.display(.title2))
                    .foregroundStyle(SpindlePalette.ink)
                Text("Nothing was changed. Close Spindle and open it again.")
                    .font(.callout)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.foodUnreadable)
        }
    }

    @ViewBuilder private var log: some View {
        if !finder.isSearching {
            FoodDaySummary(
                entries: entries,
                target: health.todayNutritionTarget ?? health.baseNutritionTarget,
                otherKcal: fitatuKcal,
                day: Binding { day } set: { pastDay = $0 == health.currentDayStart ? nil : $0 },
                today: health.currentDayStart,
                calendar: health.calendar
            ) { path.append(.nutrients) }
        }
        FoodFinderSection(
            finder: finder,
            health: health,
            path: $path,
            purpose: .log,
            ask: ask,
            addAgain: addAgain
        ) { EmptyView() }
        if !finder.isSearching {
            entriesSection
        }
    }

    private var day: Date {
        pastDay ?? health.currentDayStart
    }

    private var entries: [FoodEntry] {
        health.foodEntries(on: day)
    }

    /// What Fitatu sent through Apple Health for the same day. Shown because it is not counted.
    private var fitatuKcal: Int? {
        let id = DailyHealthSnapshot.dayIdentifier(for: day, calendar: health.calendar)
        return entries.isEmpty ? nil : health.fitatuHealthKitByDayId[id]?.nutrition?.caloriesKcal
    }

    private var moreMenu: some View {
        Menu("More", systemImage: "ellipsis") {
            Button("All nutrients", systemImage: "list.bullet") { path.append(.nutrients) }
            Button("Food goals", systemImage: "target") { path.append(.goals) }
            Button("Import from Fitatu", systemImage: "square.and.arrow.down") { path.append(.fitatuImport) }
        }
        .accessibilityIdentifier(AccessibilityID.foodMore)
    }

    private var entriesSection: some View {
        Section(entries.isEmpty ? "" : "Eaten") {
            ForEach(entries.reversed()) { entry in
                Button {
                    path.append(.correct(entry, .log))
                } label: {
                    FoodEntryRow(entry: entry, time: entry.loggedAt)
                }
                .accessibilityHint("Opens the amount to correct it")
                .accessibilityIdentifier(AccessibilityID.foodEntry)
                .swipeActions(edge: .trailing) {
                    Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
                }
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: FoodRoute) -> some View {
        switch route {
        case let .amount(food, purpose):
            FoodAmountView(
                food: food,
                lastAmount: health.recentFoods.first { $0.id == food.id }?.lastAmount,
                purpose: purpose,
                edit: { path.append(.editor(FoodEditorStart(food: $0), purpose)) },
                save: { try await add(food, amount: $0, margin: $1, purpose: purpose) }
            )
        case let .correct(entry, purpose):
            FoodCorrectionView(
                entry: entry,
                saved: health.foods.first { $0.id == entry.foodID },
                latest: health.now(),
                save: { try await replace(entry, with: $0, purpose: purpose) },
                remove: { remove(entry, purpose: purpose) }
            )
        case let .editor(start, purpose):
            FoodEditorView(
                start: start,
                save: { try await save($0, from: route, purpose: purpose) },
                remove: health.foods.first { $0.id == start.food?.id }.map { food in
                    { deleteFood(food, from: route, purpose: purpose) }
                }
            )
        case .dish:
            FoodDishView(health: health, finder: finder, path: $path, ask: ask)
        case .nutrients:
            FoodNutrientsView(totals: FoodTotals(entries), day: day)
        case .goals: NutritionGoalsView(health: health)
        case .fitatuImport: FitatuImportView(health: health)
        }
    }
}
