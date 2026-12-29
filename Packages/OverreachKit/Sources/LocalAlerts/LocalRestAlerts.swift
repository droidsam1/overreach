import Domain
import Foundation
import UserNotifications

/// Tells the user the rest ended while the app is in the background. iOS does not show these notifications while
/// the app is open, where the timer is already visible. Permission is requested the first time a rest starts.
public struct LocalRestAlerts: RestAlertScheduler {
    private static let identifier = "rest-timer-end"

    public init() {}

    public func scheduleRestEnd(at date: Date, title: String, body: String) async -> DiagnosticOutcome {
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                return .failed(reason: .permissionDenied)
            }
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed(reason: .unavailable)
        }
        guard !Task.isCancelled else { return .cancelled }
        let interval = date.timeIntervalSinceNow
        guard interval > 0 else { return .cancelled }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        // Same identifier: replaces the alert of the previous rest.
        do {
            try await center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: trigger))
            return .succeeded
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed(reason: .unavailable)
        }
    }

    public func cancelRestEnd() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
    }
}
