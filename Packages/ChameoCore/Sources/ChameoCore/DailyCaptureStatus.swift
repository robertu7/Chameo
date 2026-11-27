import Foundation

public enum DailyCaptureStatus: Equatable {
    case captured
    case pendingToday
    case missed
    case future
    case outsideTracking
    case unknown
}

public enum DailyCaptureHistory {
    public static func status(
        for date: Date,
        captureDates: [Date],
        today: Date = Date(),
        calendar: Calendar = .current,
        isAvailable: Bool = true
    ) -> DailyCaptureStatus {
        DailyCaptureDayIndex(captureDates: captureDates, calendar: calendar)
            .status(for: date, today: today, isAvailable: isAvailable)
    }

    public static func calendarDates(
        inMonthContaining date: Date,
        calendar: Calendar = .current
    ) -> [Date] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: date) else {
            return []
        }

        let firstDay = monthInterval.start
        let weekday = calendar.component(.weekday, from: firstDay)
        let leadingDayCount = (weekday - calendar.firstWeekday + 7) % 7

        guard let gridStart = calendar.date(
            byAdding: .day,
            value: -leadingDayCount,
            to: firstDay
        ) else {
            return []
        }

        return (0..<42).compactMap {
            calendar.date(byAdding: .day, value: $0, to: gridStart)
        }
    }

    public static func isDate(
        _ date: Date,
        inSameMonthAs month: Date,
        calendar: Calendar = .current
    ) -> Bool {
        calendar.isDate(date, equalTo: month, toGranularity: .month)
    }
}

/// Normalize the history once; month cells only perform day lookups.
public struct DailyCaptureDayIndex {
    public let calendar: Calendar
    public let capturedDays: Set<Date>
    public let firstCapturedDay: Date?

    public init(captureDates: [Date], calendar: Calendar = .current) {
        self.calendar = calendar
        capturedDays = Set(captureDates.map(calendar.startOfDay(for:)))
        firstCapturedDay = capturedDays.min()
    }

    public func status(for date: Date, today: Date = Date(), isAvailable: Bool = true) -> DailyCaptureStatus {
        guard isAvailable else { return .unknown }
        let day = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: today)
        guard day <= today else { return .future }
        if capturedDays.contains(day) { return .captured }
        if day == today { return .pendingToday }
        guard let firstCapturedDay, day >= firstCapturedDay else { return .outsideTracking }
        return .missed
    }
}
