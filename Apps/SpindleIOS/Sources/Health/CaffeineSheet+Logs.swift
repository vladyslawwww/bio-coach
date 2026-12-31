import SpindleDomain
import SwiftUI

extension CaffeineSheet {
    var todayLogsSection: some View {
        let logs = wellness.todayCaffeineLogs()
        return Section("Today's Caffeine (\(logs.count))") {
            if logs.isEmpty {
                Text("No caffeine logged today.")
                    .font(.footnote)
                    .foregroundStyle(SpindlePalette.inkMuted)
            } else {
                ForEach(logs) { log in
                    HStack {
                        Image(systemName: log.source.systemImage)
                            .foregroundStyle(SpindlePalette.ink)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(log.milligrams) mg · \(log.displaySourceName)"
                                + (log.servingMillilitres.map { " · \($0) mL" } ?? ""))
                                .font(.subheadline.weight(.semibold))
                            Text(log.loggedAt.formatted(date: .omitted, time: .shortened)
                                + (log.notes.map { " · \($0)" } ?? ""))
                                .font(.footnote)
                                .foregroundStyle(SpindlePalette.inkMuted)
                        }
                        Spacer()
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            Task { _ = await wellness.deleteCaffeineLog(id: log.id) }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }
}
