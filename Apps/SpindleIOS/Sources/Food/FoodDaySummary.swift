import SpindleDomain
import SwiftUI

/// The day's energy and protein against their goals, and the switch to another day.
struct FoodDaySummary: View {
    let entries: [FoodEntry]
    let target: NutritionDailyTarget
    /// Energy another app logged for this day, which is not added.
    let otherKcal: Int?
    @Binding var day: Date
    let today: Date
    let calendar: Calendar
    let showNutrients: () -> Void

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
                daySwitch
                if entries.isEmpty {
                    Text("Nothing logged")
                        .font(SpindleType.display(.title2))
                        .foregroundStyle(SpindlePalette.ink)
                    Text("Scan a barcode or search below.")
                        .font(.footnote)
                        .foregroundStyle(SpindlePalette.inkMuted)
                } else {
                    totals
                }
            }
            .padding(.vertical, 4)
        } footer: {
            if let otherKcal {
                Text("""
                Fitatu also sent \(Double(otherKcal).kcal) for this day through Apple Health. Only what is \
                logged here counts.
                """)
            }
        }
    }

    private var totals: some View {
        let totals = FoodTotals(entries)
        return Button(action: showNutrients) {
            VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
                Text("\(totals.energyKcal.kcal) of \(target.caloriesKcal.formatted())")
                    .font(SpindleType.display(.title2))
                    .monospacedDigit()
                ProgressView(value: min(totals.energyKcal / Double(max(target.caloriesKcal, 1)), 1))
                    .tint(SpindlePalette.ink)
                    .accessibilityHidden(true)
                Text("Protein \(totals.proteinGrams.foodAmount) of \(target.proteinGrams.foodAmount) g")
                    .font(.subheadline.weight(.semibold))
                Text(detail(totals))
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            .foregroundStyle(SpindlePalette.ink)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows all nutrients")
        .accessibilityIdentifier(AccessibilityID.foodTotals)
    }

    private func detail(_ totals: FoodTotals) -> String {
        let macros = "Carbs \(totals.carbsGrams.foodAmount) g, fat \(totals.fatGrams.foodAmount) g"
        let margin = totals.energyMarginKcal
        return margin >= 1 ? "\(macros). Estimates could be off by \(margin.kcal)." : macros
    }

    private var daySwitch: some View {
        HStack {
            Button("Previous day", systemImage: "chevron.left") { move(-1) }
                .accessibilityIdentifier(AccessibilityID.foodPreviousDay)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpindlePalette.ink)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            Button("Next day", systemImage: "chevron.right") { move(1) }
                .disabled(day >= today)
                .opacity(day >= today ? 0.3 : 1)
                .accessibilityIdentifier(AccessibilityID.foodNextDay)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(SpindleTextButtonStyle())
        .foregroundStyle(SpindlePalette.ink)
    }

    private var title: String {
        if day == today {
            return "Today"
        }
        if calendar.date(byAdding: .day, value: -1, to: today) == day {
            return "Yesterday"
        }
        return day.formatted(.dateTime.weekday(.wide).day().month())
    }

    private func move(_ days: Int) {
        day = calendar.date(byAdding: .day, value: days, to: day) ?? day
    }
}

/// One logged item: what, how much, and what it came to.
struct FoodEntryRow: View {
    let entry: FoodEntry
    var time: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        typeSize.foodRow {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.foodName)
                    .font(.body)
                    .foregroundStyle(SpindlePalette.ink)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(entry.facts.energyKcal.kcal)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(SpindlePalette.ink)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let when = time.map { ", " + $0.formatted(date: .omitted, time: .shortened) } ?? ""
        let margin = entry.estimateMargin.map { ", within \(Int(($0 * 100).rounded()))%" } ?? ""
        return entry.unit.describe(entry.amount) + margin + when
    }
}
