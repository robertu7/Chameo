import ChameoCore
import SwiftUI

struct CalendarDayIndicator: View {
    let date: Date
    let status: DailyCaptureStatus
    let isSelected: Bool
    let diameter: CGFloat
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.calendar) private var calendar

    var body: some View {
        VStack(spacing: 1) {
            Text(date, format: .dateTime.day())
                .fontWeight(calendar.isDateInToday(date) ? .semibold : .regular)
            marker
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
        }
        .frame(minWidth: diameter, minHeight: diameter)
        .background {
            if isSelected {
                Circle().fill(Color.accentColor.opacity(contrast == .increased ? 0.30 : 0.16))
            }
        }
    }

    @ViewBuilder private var marker: some View {
        switch status {
        case .captured: Circle().fill(.green)
        case .pendingToday: Circle().fill(.orange)
        case .missed: Circle().strokeBorder(.secondary, lineWidth: 1)
        case .future, .outsideTracking, .unknown: Color.clear
        }
    }
}
