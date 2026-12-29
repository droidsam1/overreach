import Domain
import FeatureSettings
import FeatureToday
import Foundation
import LocalAlerts
import SettingsPresentation
import SwiftUI
import TodayPresentation

extension Notification.Name {
    /// The daily reminder was tapped: show Today.
    static let openTodayFromReminder = Notification.Name("overreach.reminder.today")
    /// Today's check-in was saved outside Today, which reads it again.
    static let checkInSavedOutsideToday = Notification.Name("overreach.checkin.saved")
}

extension AppContainer {
    private static let reminderPreferenceKey = "reminders.checkin"

    /// The reminder preference stays on this device, not in backups or the profile.
    func makeCheckInReminderModel() -> CheckInReminderModel {
        let defaults = Self.isUITesting ? UserDefaults(suiteName: Self.uiTestingSuite) ?? .standard : .standard
        let key = Self.reminderPreferenceKey
        let saved = defaults.data(forKey: key).flatMap {
            try? JSONDecoder().decode(CheckInReminderPreference.self, from: $0)
        }
        let scheduler: any DailyReminderScheduler = Self.isUITesting ? QuietDailyReminders() : LocalDailyReminders()
        let preference = saved ?? CheckInReminderPreference()
        return CheckInReminderModel(scheduler: scheduler, preference: preference) { preference in
            if let data = try? JSONEncoder().encode(preference) { defaults.set(data, forKey: key) }
        }
    }

    /// What a session report opens to log soreness or discomfort.
    func dailyCheckInSheet() -> AnyView {
        let checkIns = checkIns
        let backup = backup
        return AnyView(DailyCheckInSheet(
            load: { try? await CheckInModel.today(checkIns: checkIns, backup: backup) },
            onSaved: { NotificationCenter.default.post(name: .checkInSavedOutsideToday, object: nil) }
        ))
    }
}

/// UI tests must not open the notification permission sheet.
private struct QuietDailyReminders: DailyReminderScheduler {
    func requestPermission() async -> Bool { true }
    func permission() async -> NotificationPermission { .granted }
    func scheduleDaily(id: String, hour: Int, minute: Int, title: String, body: String) async -> Bool { true }
    func cancelDaily(id: String) async {}
}
