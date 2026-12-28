import DesignSystem
import SettingsPresentation
import SwiftUI
#if os(iOS)
import UIKit
#endif

extension EnvironmentValues {
    /// The daily check-in reminder, injected by the App. `nil` hides its section.
    @Entry public var checkInReminder: CheckInReminderModel? = Optional.none
}

/// Toggle and time of the daily check-in reminder.
struct CheckInReminderSection: View {
    let model: CheckInReminderModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            Toggle(model.toggleTitle, isOn: Binding(
                get: { model.isOn },
                set: { isOn in Task { await model.setEnabled(isOn) } }
            ))
            if model.isOn {
                DatePicker(model.timeTitle, selection: time, displayedComponents: .hourAndMinute)
            }
            if let message = model.message {
                InlineNotice(Text(message), tone: .caution)
                #if os(iOS)
                if model.isPermissionDenied, let url = URL(string: UIApplication.openSettingsURLString) {
                    Button(model.openSettingsTitle) { openURL(url) }
                }
                #endif
            }
        } footer: {
            Text(model.detail)
        }
        .task { await model.load() }
    }

    private var time: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: model.hour, minute: model.minute, second: 0, of: .now) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                Task { await model.setTime(hour: parts.hour ?? model.hour, minute: parts.minute ?? model.minute) }
            }
        )
    }
}
