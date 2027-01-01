import SpindleDomain
import SwiftUI

extension HydrationSheet {
    var beverageLogSection: some View {
        Section("Log other drink") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BeverageKind.allCases) { kind in
                        let selected = selectedBeverage == kind
                        Button {
                            selectedBeverage = kind
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: kind.systemImage).font(.subheadline)
                                Text(kind.displayName).font(.footnote.weight(.semibold))
                                Text("counts \(kind.hydrationPercent)%").font(.footnote)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .foregroundStyle(selected ? SpindlePalette.canvasPrimary : SpindlePalette.ink)
                            .background(
                                selected ? SpindlePalette.ink : SpindlePalette.surfaceSunken,
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                ForEach(vesselPresets, id: \.self) { ml in
                    Button("+\(ml)") {
                        Task { _ = await wellness.logBeverage(amountMillilitres: ml, kind: selectedBeverage) }
                    }
                    .font(.footnote.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(SpindlePalette.surfaceSunken, in: Capsule())
                    .buttonStyle(.plain)
                }
            }

            HStack {
                TextField("Custom mL", text: $customAmountText)
                    .keyboardType(.numberPad)
                Button("Add") {
                    guard let ml = Int(customAmountText), ml > 0 else { return }
                    customAmountText = ""
                    Task { _ = await wellness.logBeverage(amountMillilitres: ml, kind: selectedBeverage) }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpindlePalette.ink)
            }
        }
    }

    var todayLogsSection: some View {
        let logs = wellness.waterLogs()
        return Section("Today's drinks (\(logs.count))") {
            if logs.isEmpty {
                Text("No drinks logged yet today.")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            } else {
                ForEach(logs) { log in
                    HStack {
                        Image(systemName: log.beverageKind.systemImage)
                            .foregroundStyle(SpindlePalette.ink)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(log.amountMillilitres) mL \(log.beverageKind.displayName)")
                                .font(.subheadline.weight(.medium))
                            let time = log.loggedAt.formatted(date: .omitted, time: .shortened)
                            Text("\(log.effectiveHydrationMillilitres) mL counted, \(time)")
                                .font(.footnote)
                                .foregroundStyle(SpindlePalette.inkMuted)
                        }
                        Spacer()
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            Task { await wellness.deleteWaterLog(id: log.id) }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }
}
