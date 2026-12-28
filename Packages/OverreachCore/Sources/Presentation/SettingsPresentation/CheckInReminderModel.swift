import Domain
import Foundation
import Observation
import PresentationKit

/// The daily check-in reminder as chosen on this device. Off until the user turns it on.
public struct CheckInReminderPreference: Codable, Equatable, Sendable {
    public var isOn: Bool
    public var hour: Int
    public var minute: Int

    public init(isOn: Bool = false, hour: Int = 8, minute: Int = 0) {
        self.isOn = isOn
        self.hour = hour
        self.minute = minute
    }
}

@MainActor
@Observable
public final class CheckInReminderModel {
    nonisolated public static let identifier = "daily-check-in"

    public private(set) var isOn: Bool
    public private(set) var hour: Int
    public private(set) var minute: Int
    /// Notifications are turned off for the app, so the reminder cannot show.
    public private(set) var isPermissionDenied = false
    private var failedToSchedule = false
    /// Counts the user's changes, so a check that started before one leaves the outcome to it.
    private var changes = 0

    private let scheduler: any DailyReminderScheduler
    private let savePreference: (CheckInReminderPreference) -> Void
    @ObservationIgnored private var lastChange: Task<Void, Never>?

    public init(
        scheduler: any DailyReminderScheduler, preference: CheckInReminderPreference = CheckInReminderPreference(),
        savePreference: @escaping (CheckInReminderPreference) -> Void = { _ in }
    ) {
        self.scheduler = scheduler
        self.isOn = preference.isOn
        self.hour = preference.hour
        self.minute = preference.minute
        self.savePreference = savePreference
    }

    public var toggleTitle: String { L10n.text("Daily check-in reminder") }
    public var timeTitle: String { L10n.text("Time") }
    public var detail: String {
        L10n.text("A daily notification that opens Today, so you can log how you feel.")
    }
    public var openSettingsTitle: String { L10n.text("Open iPhone Settings") }

    public var message: String? {
        if isPermissionDenied {
            return L10n.text(
                "Notifications are off for Overreach. Allow them in iPhone Settings to get the reminder."
            )
        }
        return failedToSchedule ? L10n.text("Could not schedule the reminder. Try again.") : nil
    }

    /// Reads the current permission and schedules an enabled reminder again. Never asks for permission. A reminder
    /// restored to an iPhone that was never asked is turned off.
    public func load() async {
        await inOrder { await self.apply(asking: false) }
    }

    /// Turning it on asks for permission; a refusal leaves it off with a message.
    public func setEnabled(_ enabled: Bool) async {
        changes += 1
        isOn = enabled
        await inOrder { await self.apply(asking: enabled) }
    }

    public func setTime(hour: Int, minute: Int) async {
        guard hour != self.hour || minute != self.minute else { return }
        changes += 1
        self.hour = hour
        self.minute = minute
        await inOrder { await self.apply(asking: false) }
    }

    /// One change at a time, so an earlier one cannot schedule over a later one.
    private func inOrder(_ change: @escaping @MainActor () async -> Void) async {
        let previous = lastChange
        let task = Task { @MainActor in
            await previous?.value
            await change()
        }
        lastChange = task
        await task.value
    }

    private func apply(asking: Bool) async {
        failedToSchedule = false
        let change = changes
        guard isOn else {
            // A refusal keeps its message until notifications are allowed or the next attempt.
            if isPermissionDenied, await scheduler.permission() == .granted { isPermissionDenied = false }
            await scheduler.cancelDaily(id: Self.identifier)
            save()
            return
        }
        let permission: NotificationPermission = if asking {
            await scheduler.requestPermission() ? .granted : .denied
        } else {
            await scheduler.permission()
        }
        guard change == changes else { return }
        isPermissionDenied = permission == .denied
        guard permission == .granted else {
            // A refusal of an already enabled reminder keeps the choice, so allowing notifications restores it.
            if asking || permission == .notAsked { isOn = false }
            await scheduler.cancelDaily(id: Self.identifier)
            save()
            return
        }
        let scheduled = await scheduler.scheduleDaily(
            id: Self.identifier, hour: hour, minute: minute, title: L10n.text("Daily check-in"),
            body: L10n.text("How do you feel today?")
        )
        failedToSchedule = !scheduled
        if !scheduled { isOn = false }
        save()
    }

    private func save() {
        savePreference(CheckInReminderPreference(isOn: isOn, hour: hour, minute: minute))
    }
}
