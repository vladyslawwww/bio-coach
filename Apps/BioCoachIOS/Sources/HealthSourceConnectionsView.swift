import BioCoachSync
import SwiftUI

struct HealthSourceConnectionsView: View {
    let store: HealthStore
    @State private var pendingRemoval: HealthSource?
    @State private var removalFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Health sources")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Disconnecting stops new sync. Past imported records with provenance are kept.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if removalFailed {
                Text("Couldn’t remove imported records. Nothing was changed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(HealthSource.allCases) { source in
                HealthSourceConnectionRow(source: source, store: store) {
                    pendingRemoval = source
                    removalFailed = false
                }
            }
        }
        .padding(.top, 8)
        .confirmationDialog(
            "Remove imported records?",
            isPresented: Binding(
                get: { pendingRemoval != nil },
                set: {
                    if !$0 {
                        pendingRemoval = nil
                    }
                }
            ),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { source in
            Button("Remove \(source.displayName) imported records", role: .destructive) {
                Task { await removeRetained(source) }
            }
            .accessibilityIdentifier("biocoach.health.confirmRemoveRetained")
            Button("Keep records", role: .cancel) { pendingRemoval = nil }
                .accessibilityIdentifier("biocoach.health.keepRetained")
        } message: { source in
            Text(
                "Disconnecting stops new sync and keeps past records. This removes retained "
                    + "\(source.displayName) imports only. Manual check-ins are not removed."
            )
        }
    }

    private func removeRetained(_ source: HealthSource) async {
        do {
            try await store.removeRetainedRecords(for: source)
            pendingRemoval = nil
        } catch {
            removalFailed = true
        }
    }
}

private struct HealthSourceConnectionRow: View {
    let source: HealthSource
    let store: HealthStore
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(source.displayName).font(.body.bold())
                Spacer()
                Text(store.isConnected(source) ? "Connected" : "Disconnected")
                    .font(.callout)
                    .foregroundStyle(store.isConnected(source) ? .primary : .secondary)
                statusIdentifier
            }
            Text("\(store.retainedCount(for: source)) retained imported records. Provenance is preserved.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                HealthSourceConnectButton(source: source, store: store)
                removeButton
            }
            .buttonStyle(.bordered)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var removeButton: some View {
        if source == .appleHealth {
            Button("Remove imported records", action: onRemove)
                .accessibilityIdentifier("biocoach.health.removeRetained.appleHealth")
        } else {
            Button("Remove imported records", action: onRemove)
                .accessibilityIdentifier("biocoach.health.removeRetained.fitatu")
        }
    }

    @ViewBuilder
    private var statusIdentifier: some View {
        if source == .appleHealth {
            Text("").accessibilityIdentifier("biocoach.health.sourceStatus.appleHealth")
        } else {
            Text("").accessibilityIdentifier("biocoach.health.sourceStatus.fitatu")
        }
    }
}
