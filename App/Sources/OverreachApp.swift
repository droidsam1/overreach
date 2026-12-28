import DesignSystem
import FeatureSettings
import LocalAlerts
import SettingsPresentation
import SwiftUI

@main
struct OverreachApp: App {
    @State private var container: AppContainer
    @State private var checkInReminder: CheckInReminderModel
    private let reminderTaps: ReminderTaps
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let container = AppContainer.isUITesting ? AppContainer.uiTesting() : AppContainer.live()
        _container = State(initialValue: container)
        _checkInReminder = State(initialValue: container.makeCheckInReminderModel())
        // Set before launch finishes, so a tap that opens the app is delivered too.
        reminderTaps = ReminderTaps.install(identifier: CheckInReminderModel.identifier) {
            NotificationCenter.default.post(name: .openTodayFromReminder, object: nil)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(container: container)
                .environment(\.checkInReminder, checkInReminder)
                .environment(\.dailyCheckInSheet) { [container] in container.dailyCheckInSheet() }
                .onOpenURL { url in container.enqueuePlanDocument(url) }
                // Schedules an enabled reminder again, without asking for permission.
                .task { await checkInReminder.load() }
        }
        // Notifications may have been allowed again in iPhone Settings.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await checkInReminder.load() } }
        }
    }
}
