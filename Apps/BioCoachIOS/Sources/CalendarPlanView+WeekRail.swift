import SwiftUI

extension CalendarPlanView {
    var weekRail: some View {
        Section("This week") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BioSpacing.sm) {
                    ForEach(0 ..< 7, id: \.self) { offset in
                        weekDay(offset)
                    }
                }
            }
        }
    }

    private func weekDay(_ offset: Int) -> some View {
        let date = Calendar.current.date(
            byAdding: .day,
            value: offset,
            to: Calendar.current.startOfDay(for: start)
        ) ?? start
        let isSelected = Calendar.current.isDate(date, inSameDayAs: start)
        return VStack(spacing: 4) {
            Text(date.formatted(.dateTime.weekday(.narrow)))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(date.formatted(.dateTime.day()))
                .font(.headline)
        }
        .frame(width: 44, height: 58)
        .bioCardChrome(
            radius: BioRadius.chip,
            tint: isSelected ? BioColor.strength : nil,
            sunken: !isSelected
        )
    }
}
