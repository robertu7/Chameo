import SwiftUI
import WidgetKit

private struct DayEntry: TimelineEntry {
    let date: Date
    let captured: Bool?
}

private struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { DayEntry(date: .now, captured: false) }
    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) { completion(today()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let entry = today()
        let tomorrow = Calendar.current.dateInterval(of: .day, for: entry.date)!.end
        completion(Timeline(entries: [entry, DayEntry(date: tomorrow, captured: nil)], policy: .after(tomorrow)))
    }
    private func today() -> DayEntry {
        let status = WidgetStatus.read()
        let captured = status.flatMap { Calendar.current.isDateInToday($0.day) ? $0.captured : nil }
        return DayEntry(date: .now, captured: captured)
    }
}

private struct DayView: View {
    let entry: DayEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let symbol = entry.captured == true ? "checkmark.circle.fill" : "camera.fill"
        let title: LocalizedStringKey = entry.captured == true ? "Captured today" : entry.captured == false ? "Take today’s Chameo" : "Open Chameo"
        Group {
            if family == .accessoryCircular {
                Image(systemName: symbol).accessibilityLabel(title)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: symbol).foregroundStyle(entry.captured == true ? Color.green : .orange)
                    Text(title).font(.headline)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.containerBackground(.background, for: .widget)
            .widgetURL(URL(string: "chameo-phone://today"))
    }
}

@main
struct DailyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ChameoToday", provider: DayProvider()) { DayView(entry: $0) }
            .configurationDisplayName("Daily Chameo")
            .description("See today’s capture and open Chameo.")
            .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}
