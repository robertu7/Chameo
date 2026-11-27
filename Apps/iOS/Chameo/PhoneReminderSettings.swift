import SwiftUI
import UserNotifications

struct PhoneReminderSettings: View {
    @State private var enabled: Bool
    @State private var frequency: ReminderRepeat
    @State private var date: Date
    @State private var weekday: Int
    @State private var busy = false
    @State private var next: Date?
    @State private var denied = false
    @State private var error: String?
    @Environment(\.scenePhase) private var phase

    init() {
        let settings = StoredReminderSettings.load()
        let hasDate = UserDefaults.standard.object(forKey: AppPreferenceKey.reminderDate) != nil
        let initial = hasDate ? settings.date : Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 9), matchingPolicy: .nextTime) ?? Date()
        _date = State(initialValue: initial)
        _weekday = State(initialValue: (1...7).contains(settings.weekday) ? settings.weekday : Calendar.current.component(.weekday, from: initial))
        _frequency = State(initialValue: hasDate ? settings.repeatMode : .daily)
        _enabled = State(initialValue: settings.isEnabled)
    }

    var body: some View {
        Form {
            Section {
                Toggle("Enable Reminders", isOn: $enabled)
            } footer: { Text("Skip days when you’ve already saved a Chameo.") }
            if enabled {
                Section("Schedule") {
                    Picker("Frequency", selection: $frequency) {
                        ForEach(ReminderRepeat.allCases) { Text($0.title).tag($0) }
                    }
                    if frequency == .weekly {
                        Picker("Weekday", selection: $weekday) {
                            ForEach(1...7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0-1]).tag($0) }
                        }
                    }
                    if frequency == .none { DatePicker("Date", selection: $date, displayedComponents: .date) }
                    DatePicker("Time", selection: $date, displayedComponents: .hourAndMinute)
                }
            }
            if let next { LabeledContent("Next reminder", value: next.formatted(date: .abbreviated, time: .shortened)) }
            if denied { Section { SettingsLink() } footer: { Text("Allow Notifications in System Settings to schedule reminders.") } }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle("Reminders")
        .disabled(busy)
        .toolbar {
            Button("Save") {
                busy = true
                Task {
                    defer { busy = false }
                    do {
                        if enabled && frequency == .none && date <= Date() { error = L10n.string("Choose a future time."); return }
                        try await ReminderService.updateReminder(isEnabled: enabled, date: date, repeatMode: frequency, weekday: weekday)
                        error = nil
                    } catch { self.error = error.localizedDescription }
                    await refresh()
                }
            }.disabled(busy)
        }
        .task(id: phase) { if phase == .active { await refresh() } }
    }

    private func refresh() async {
        denied = await ReminderService.authorizationStatus() == .denied
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        next = requests.filter { ReminderService.isReminderIdentifier($0.identifier) }
            .compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.min()
    }
}

@MainActor
final class PhoneDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, ObservableObject {
    @Published var openCamera = false

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if ReminderService.isReminderIdentifier(response.notification.request.identifier), response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            await MainActor.run { openCamera = true }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        ReminderService.shouldPresentReminderNotification(identifier: notification.request.identifier) ? [.banner, .sound] : []
    }
}
