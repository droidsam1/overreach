import Domain
import Foundation
import SettingsPresentation
import Testing

private actor FakeReminders: DailyReminderScheduler {
    private var allows: Bool
    private let asked: Bool
    private let schedules: Bool
    private(set) var permissionRequests = 0
    private(set) var pending: [String: Int] = [:]

    init(allows: Bool = true, asked: Bool = true, schedules: Bool = true) {
        self.allows = allows
        self.asked = asked
        self.schedules = schedules
    }

    func requestPermission() async -> Bool {
        permissionRequests += 1
        return allows
    }

    func permission() async -> NotificationPermission {
        allows ? .granted : asked ? .denied : .notAsked
    }

    func allow() { allows = true }

    func scheduleDaily(id: String, hour: Int, minute: Int, title: String, body: String) async -> Bool {
        if schedules { pending[id] = hour * 60 + minute }
        return schedules
    }

    func cancelDaily(id: String) async { pending[id] = nil }
}

private final class Saved: @unchecked Sendable {
    var value: CheckInReminderPreference?
}

@MainActor
@Suite("Daily check-in reminder")
struct CheckInReminderModelTests {
    private let id = CheckInReminderModel.identifier

    private func model(
        _ reminders: FakeReminders, _ preference: CheckInReminderPreference = CheckInReminderPreference(),
        saved: Saved = Saved()
    ) -> CheckInReminderModel {
        CheckInReminderModel(scheduler: reminders, preference: preference) { saved.value = $0 }
    }

    @Test func isOffByDefaultAndAsksNothing() async {
        let reminders = FakeReminders()
        let model = model(reminders)

        await model.load()

        #expect(!model.isOn)
        #expect(await reminders.permissionRequests == 0)
        #expect(await reminders.pending.isEmpty)
    }

    @Test func enablingAsksAndSchedulesAtTheChosenTime() async {
        let reminders = FakeReminders()
        let saved = Saved()
        let model = model(reminders, saved: saved)

        await model.setEnabled(true)
        await model.setTime(hour: 21, minute: 30)

        #expect(await reminders.permissionRequests == 1)
        #expect(await reminders.pending == [id: 21 * 60 + 30])
        #expect(saved.value == CheckInReminderPreference(isOn: true, hour: 21, minute: 30))
        #expect(model.message == nil)
    }

    @Test func aRefusalLeavesItOffWithAMessage() async {
        let reminders = FakeReminders(allows: false)
        let saved = Saved()
        let model = model(reminders, saved: saved)

        await model.setEnabled(true)

        #expect(!model.isOn)
        #expect(model.isPermissionDenied)
        #expect(model.message != nil)
        #expect(saved.value?.isOn == false)
        #expect(await reminders.pending.isEmpty)
    }

    @Test func disablingCancels() async {
        let reminders = FakeReminders()
        let model = model(reminders)

        await model.setEnabled(true)
        await model.setEnabled(false)

        #expect(await reminders.pending.isEmpty)
    }

    @Test func aSavedReminderIsScheduledAgainWithoutAsking() async {
        let reminders = FakeReminders()
        let model = model(reminders, CheckInReminderPreference(isOn: true, hour: 7, minute: 15))

        await model.load()

        #expect(await reminders.permissionRequests == 0)
        #expect(await reminders.pending == [id: 7 * 60 + 15])
    }

    @Test func permissionRevokedLaterKeepsTheChoiceAndSaysWhy() async {
        let model = model(FakeReminders(allows: false), CheckInReminderPreference(isOn: true))

        await model.load()

        #expect(model.isOn)
        #expect(model.isPermissionDenied)
        #expect(model.message != nil)
    }

    @Test func allowingNotificationsAgainRestoresTheReminder() async {
        let reminders = FakeReminders(allows: false)
        let model = model(reminders, CheckInReminderPreference(isOn: true, hour: 7, minute: 15))
        await model.load()

        await reminders.allow()
        await model.load()

        #expect(await reminders.pending == [id: 7 * 60 + 15])
        #expect(model.message == nil)
    }

    @Test func allowingNotificationsAfterARefusalClearsTheMessage() async {
        let reminders = FakeReminders(allows: false)
        let model = model(reminders)
        await model.setEnabled(true)

        await reminders.allow()
        await model.load()

        #expect(!model.isOn)
        #expect(model.message == nil)
    }

    @Test func aRestoredReminderNeverAskedForIsTurnedOff() async {
        let saved = Saved()
        let reminders = FakeReminders(allows: false, asked: false)
        let model = model(reminders, CheckInReminderPreference(isOn: true), saved: saved)

        await model.load()

        #expect(!model.isOn)
        #expect(model.message == nil)
        #expect(saved.value?.isOn == false)
        #expect(await reminders.permissionRequests == 0)
    }

    @Test func aSchedulingFailureTurnsItOff() async {
        let model = model(FakeReminders(schedules: false))

        await model.setEnabled(true)

        #expect(!model.isOn)
        #expect(model.message != nil)
    }
}
