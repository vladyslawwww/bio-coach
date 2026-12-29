import BioCoachDomain
import SwiftUI

extension MinimalHealthView {
    private static let checkInTagOptions = [
        "Great Sleep", "High Focus", "Sore", "Wired", "Travel", "Sick",
    ]

    var hydrationCard: some View {
        let effective = wellness.todayEffectiveWaterMl()
        let goal = wellness.todayWaterGoalMl
        let bottlesDone = wellness.todayBottlesCompleted()
        let ratio = min(Double(effective) / Double(max(goal, 1)), 1.0)

        return BioSurfaceCard(tint: BioColor.longevity) {
            HStack(alignment: .center, spacing: BioSpacing.sm) {
                Button { showHydrationSheet = true } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "drop.fill").foregroundStyle(BioColor.longevity)
                            Text("Hydration").font(.subheadline.weight(.semibold))
                        }
                        Text(String(
                            format: "%.1f / %d bottles · %d mL",
                            bottlesDone,
                            wellness.todayBottleGoal,
                            effective
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        _ = await wellness.logOneBottle()
                        feedbackNotice = wellness.status
                    }
                } label: {
                    Label("1 Bottle", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(BioColor.longevity.opacity(0.18), in: Capsule())
                        .foregroundStyle(BioColor.longevity)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.healthWaterQuickLog)
            }
            ProgressView(value: ratio)
                .tint(BioColor.longevity)
        }
    }

    var supplementsAndCaffeineRow: some View {
        let stack = wellness.snapshot.allSupplements
        let takenCount = wellness.todayTakenSupplementIDs()
            .intersection(Set(stack.map(\.id))).count
        let cafMg = wellness.todayCaffeineMg()
        let cafLimit = wellness.snapshot.effectiveCaffeinePolicy.dailyLimitMg
        let bedtimeMg = wellness.estimatedBedtimeCaffeineMg()

        return HStack(spacing: BioSpacing.sm) {
            BioSurfaceCard(tint: BioColor.consistency) {
                Button { showSupplementsSheet = true } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Image(systemName: "pills.fill").font(.caption)
                                .foregroundStyle(BioColor.consistency)
                            Text("Stack").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Spacer()
                        }
                        Text(stack.isEmpty ? "Set up" : "\(takenCount) / \(stack.count)")
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        if stack.isEmpty {
                            showSupplementsSheet = true
                        } else {
                            _ = await wellness.logAllDueSupplements()
                            feedbackNotice = wellness.status
                        }
                    }
                } label: {
                    Text(stack.isEmpty ? "Add Stack" : "Take Due")
                        .font(.caption2.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(BioColor.consistency.opacity(0.18), in: Capsule())
                        .foregroundStyle(BioColor.consistency)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.healthSupplementQuickLog)
            }

            Button { showCaffeineSheet = true } label: {
                BioSurfaceCard(tint: BioColor.physique) {
                    HStack(spacing: 5) {
                        Image(systemName: "cup.and.saucer.fill").font(.caption)
                            .foregroundStyle(BioColor.physique)
                        Text("Caffeine").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                    }
                    Text("\(cafMg) mg")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text(cafMg == 0 ? "Cap \(cafLimit) mg" : "~\(bedtimeMg) mg at 23:00")
                        .font(.caption2.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(BioColor.physique.opacity(0.18), in: Capsule())
                        .foregroundStyle(BioColor.physique)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.healthCaffeineCard)
        }
    }

    var quickCheckInCard: some View {
        BioSurfaceCard(tint: BioColor.readiness) {
            Text("Quick Check-In")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            ratingStrip(title: "Mood", value: $mood, accent: BioColor.longevity)
            ratingStrip(title: "Energy", value: $energy, accent: BioColor.consistency)
            ratingStrip(title: "Stress", value: $stress, accent: BioColor.physique)
            tagStrip
        }
    }

    private var tagStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Self.checkInTagOptions, id: \.self) { tag in
                    let active = selectedTags.contains(tag)
                    Button(tag) {
                        if active {
                            selectedTags.remove(tag)
                        } else {
                            selectedTags.insert(tag)
                        }
                        saveCheckIn()
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        active ? BioColor.readiness.opacity(0.22) : BioColor.surfaceSunken,
                        in: Capsule()
                    )
                    .foregroundStyle(active ? BioColor.readiness : .secondary)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func ratingStrip(title: String, value: Binding<Int>, accent: Color) -> some View {
        let selectedLabel: Color = colorScheme == .dark ? BioColor.canvasPrimary : .white
        return HStack {
            Text(title)
                .font(.subheadline)
                .frame(width: 58, alignment: .leading)
            Spacer()
            HStack(spacing: 6) {
                ForEach(1 ... 5, id: \.self) { level in
                    let selected = value.wrappedValue == level
                    Button("\(level)") {
                        value.wrappedValue = level
                        saveCheckIn()
                    }
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .frame(width: 36, height: 34)
                    .background(selected ? accent : BioColor.surfaceSunken, in: Capsule())
                    .foregroundStyle(selected ? selectedLabel : Color.primary)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func saveCheckIn() {
        health.draft.mood = mood
        health.draft.energy = energy
        health.draft.stress = stress
        health.draft.tags = Array(selectedTags).sorted()
        Task {
            if await health.saveCheckIn() {
                feedbackNotice = "Check-in saved"
            } else {
                feedbackNotice = nil
            }
        }
    }
}
