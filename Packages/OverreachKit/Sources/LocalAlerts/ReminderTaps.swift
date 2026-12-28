import Foundation
@preconcurrency import UserNotifications

/// Reports a tap on one notification, so the App can route it. Other notifications keep the system behavior.
public final class ReminderTaps: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let identifier: String
    private let onTap: @MainActor @Sendable () -> Void

    private init(identifier: String, onTap: @escaping @MainActor @Sendable () -> Void) {
        self.identifier = identifier
        self.onTap = onTap
    }

    /// Call once at launch and keep the result: the notification center holds its delegate weakly.
    public static func install(
        identifier: String, onTap: @escaping @MainActor @Sendable () -> Void
    ) -> ReminderTaps {
        let taps = ReminderTaps(identifier: identifier, onTap: onTap)
        UNUserNotificationCenter.current().delegate = taps
        return taps
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let tapped = response.notification.request.identifier == identifier
        completionHandler()
        guard tapped else { return }
        let onTap = onTap
        Task { @MainActor in onTap() }
    }
}
