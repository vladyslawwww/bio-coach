import BioCoachDomain
import SwiftUI

extension CaffeineSheet {
    var logEntrySection: some View {
        Section("Log Caffeine") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CaffeineSource.allCases) { source in
                        let active = selectedSource == source
                        Button {
                            selectedSource = source
                            mgText = String(source == .v60Filter
                                ? v60Serving?.estimatedCaffeineMilligrams ?? source.defaultMilligrams
                                : source.defaultMilligrams)
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: source.systemImage).font(.subheadline)
                                Text(source.displayName).font(.caption2.weight(.semibold))
                                Text(source == .v60Filter ? "200 mL" : "\(source.defaultMilligrams) mg")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                active ? BioColor.consistency.opacity(0.22) : BioColor.surfaceSunken,
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if selectedSource == .custom {
                TextField("Source name (e.g. Yerba Mate)", text: $customSourceLabel)
            }

            if selectedSource == .v60Filter {
                v60EntryFields
            }

            HStack {
                Text("Amount (mg)")
                Spacer()
                TextField("mg", text: $mgText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
            }

            DatePicker("Time Consumed", selection: $loggedAt, displayedComponents: [.date, .hourAndMinute])

            TextField("Note (optional)", text: $notes)

            Button {
                Task { await saveCaffeineEntry() }
            } label: {
                Label("Log Caffeine", systemImage: "bolt.fill")
            }
            .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.consistency))
            .disabled(selectedSource == .v60Filter && v60Serving == nil)
        }
    }

    private var v60Serving: V60Serving? {
        Int(v60VolumeText).flatMap(V60Serving.init(millilitres:))
    }

    @ViewBuilder
    private var v60EntryFields: some View {
        TextField("Serving (mL)", text: $v60VolumeText)
            .keyboardType(.numberPad)
            .onChange(of: v60VolumeText) { _, _ in
                if let v60Serving {
                    mgText = String(v60Serving.estimatedCaffeineMilligrams)
                }
            }
        if let v60Serving {
            Text("6 g per 100 mL · \(v60Serving.coffeeGrams.formatted()) g coffee · Caffeine is an estimate")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func saveCaffeineEntry() async {
        guard let mg = Int(mgText), mg > 0 else { return }
        let source = selectedSource
        let serving = v60Serving
        guard source != .v60Filter || serving != nil else { return }
        if await wellness.logCaffeine(
            milligrams: mg,
            source: source,
            customSourceLabel: source == .custom ? customSourceLabel : nil,
            loggedAt: loggedAt,
            notes: notes,
            servingMillilitres: source == .v60Filter ? serving?.millilitres : nil
        ) != nil {
            notes = ""
            loggedAt = Date()
        }
    }
}
