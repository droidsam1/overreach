import Domain
import Foundation
import Testing
import TrendsPresentation

private struct SleepOpportunitySource: MetricsSource {
    let kind = DataSourceKind.garmin
    let days: [DailyMetrics]

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        days.filter { range.contains($0.day) }
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

private struct SleepOpportunityCheckIns: CheckInRepository {
    let entry: CheckIn

    func checkIn(for day: CalendarDay) async throws -> CheckIn? { day == entry.day ? entry : nil }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        range.contains(entry.day) ? [entry] : []
    }

    func save(_ checkIn: CheckIn) async throws {}
}

private struct SleepOpportunityProfile: ProfileRepository {
    let goal: TrainingGoal

    func profile() async throws -> AthleteProfile { AthleteProfile(goal: goal) }
    func save(_ profile: AthleteProfile) async throws {}
}

@MainActor
@Suite("Sleep opportunity in Recovery")
struct SleepOpportunityTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }()
    private let date = CalendarDay(year: 2026, month: 12, day: 9)

    private var now: Date { date.startDate(in: calendar).addingTimeInterval(12 * 3_600) }

    private func sleep(
        at now: Date, baselineHours: Double = 8, recentHours: Double = 7, shortestHours: Double? = nil
    ) -> SleepOpportunitySource {
        let today = CalendarDay(now, calendar: calendar)
        let days = (0..<35).map { offset in
            let day = today.adding(days: -offset, calendar: calendar)
            let hours = (offset == 0 ? shortestHours : nil) ?? (offset < 7 ? recentHours : baselineHours)
            let wake = day.startDate(in: calendar).addingTimeInterval(7 * 3_600)
            var sample = DailyMetrics(day: day, sources: [.garmin])
            sample.sleepEnd = wake
            sample.sleepSeconds = hours * 3_600
            sample.sleepStart = wake.addingTimeInterval(-hours * 3_600)
            return sample
        }
        return SleepOpportunitySource(days: days)
    }

    @Test func aShorterWeekOffersReviewBeforeAskingAboutTime() async throws {
        let model = RecoveryProgressModel(sources: [sleep(at: now)], calendar: calendar)
        await model.load(now: now)
        let opportunity = model.sleepOpportunity
        let reading = try #require(opportunity.reading)
        #expect(reading.summary.contains("7 h in the last week and 8 h"))
        #expect(reading.coverage.contains { $0.contains("7 of 7 nights") })
        #expect(reading.coverage.contains { $0.contains("28 of 28 nights") })
        #expect(opportunity.step == .available)
        #expect(opportunity.preview == nil)
        opportunity.review()
        #expect(opportunity.step == .question)
        opportunity.confirm(now: now)
        #expect(opportunity.preview == nil)
    }

    @Test func stableShorterSleepKeepsTheGeneralTip() async {
        let stable = 6 + 40.0 / 60
        let model = RecoveryProgressModel(
            sources: [sleep(at: now, baselineHours: stable, recentHours: stable)], calendar: calendar
        )
        await model.load(now: now)
        #expect(model.weeklySleep?.tip != nil)
        #expect(model.sleepOpportunity.reading == nil)
        #expect(model.sleepOpportunity.step == .hidden)
    }

    @Test func anAcuteShortNightTakesPrecedenceOverTheOpportunityPrompt() async {
        let model = RecoveryProgressModel(sources: [sleep(at: now, shortestHours: 5.5)], calendar: calendar)
        await model.load(now: now)
        #expect(model.weeklySleep?.rows.contains { $0.label == "Nights under 6 h" && $0.value == "1" } == true)
        #expect(model.sleepOpportunity.reading != nil)
        #expect(model.sleepOpportunity.step == .hidden)
    }

    @Test func illnessAndLocalizedPainTakePrecedenceOverTheOpportunityPrompt() async {
        let precaution: [CheckIn] = [
            CheckIn(day: date, isSick: true),
            CheckIn(day: date, exerciseWarningSigns: true),
            CheckIn(
                day: date, localizedPain: LocalizedPain(zone: .knee, onset: .suddenDuringSession, limitsMovement: true)
            ),
        ]
        for entry in precaution {
            let model = RecoveryProgressModel(
                sources: [sleep(at: now)], checkIns: SleepOpportunityCheckIns(entry: entry), calendar: calendar
            )
            await model.load(now: now)
            #expect(model.sleepOpportunity.reading != nil)
            #expect(model.sleepOpportunity.step == .hidden)
        }
    }

    @Test(arguments: [true, false])
    func enoughTimeAndSkipSuppressTheRestOfTheWeek(enough: Bool) async throws {
        var stored: SleepOpportunityModel.StoredWeek?
        let opportunity = SleepOpportunityModel { stored = $0 }
        let model = RecoveryProgressModel(sources: [sleep(at: now)], calendar: calendar, sleepOpportunity: opportunity)
        await model.load(now: now)
        opportunity.review()
        if enough {
            opportunity.enoughOpportunity()
        } else {
            opportunity.skip()
        }
        let disposition = try #require(stored)
        #expect(disposition.window == nil)
        #expect(opportunity.step == .hidden)

        let restored = SleepOpportunityModel(storedWeek: disposition)
        let relaunched = RecoveryProgressModel(
            sources: [sleep(at: now)], calendar: calendar, sleepOpportunity: restored
        )
        await relaunched.load(now: now)
        #expect(restored.step == .hidden)

        let nextWeek = date.adding(days: 7, calendar: calendar).startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let nextModel = RecoveryProgressModel(
            sources: [sleep(at: nextWeek)], calendar: calendar, sleepOpportunity: restored
        )
        await nextModel.load(now: nextWeek)
        #expect(restored.step == .available)
    }

    @Test func confirmAndUndoPersistOnceAndRespectDatedTraining() async throws {
        var saved: [SleepOpportunityModel.StoredWeek] = []
        let opportunity = SleepOpportunityModel { saved.append($0) }
        let run = PlannedRun(day: date.adding(days: 1, calendar: calendar), purpose: .race, racePriority: .primary)
        let plan = SleepOpportunityProfile(goal: TrainingGoal(kind: .hybrid, nextRun: run, priority: .running))
        let model = RecoveryProgressModel(
            sources: [sleep(at: now)], profiles: plan, calendar: calendar, sleepOpportunity: opportunity
        )
        await model.load(now: now)
        opportunity.review()
        opportunity.schedulingRestrictsSleep()
        let fixedWake = opportunity.fixedWakeUp
        let originalBedtime = opportunity.plannedBedtime
        opportunity.setExtraMinutes(60)
        let preview = try #require(opportunity.preview)
        #expect(preview.fixedWakeUp == fixedWake)
        #expect(preview.earlierBedtime == originalBedtime.addingTimeInterval(-3_600))
        #expect(opportunity.hasPlannedTraining)
        opportunity.confirm(now: now)
        #expect(saved.isEmpty)

        opportunity.setFitsSchedule(true)
        opportunity.confirm(now: now)
        opportunity.confirm(now: now)
        let storedWeek = try #require(saved.first)
        #expect(saved.count == 1)
        #expect(storedWeek.window == preview)
        let data = try JSONEncoder().encode(storedWeek)
        let restored = SleepOpportunityModel(
            storedWeek: try JSONDecoder().decode(SleepOpportunityModel.StoredWeek.self, from: data)
        ) { saved.append($0) }
        let relaunched = RecoveryProgressModel(sources: [], calendar: calendar, sleepOpportunity: restored)
        await relaunched.load(now: now)
        #expect(restored.step == .saved)
        #expect(restored.preview == preview)
        restored.undo()
        restored.undo()
        #expect(saved.count == 2)
        #expect(saved.last?.window == nil)
        #expect(try await plan.profile().goal == plan.goal)
        let afterUndo = RecoveryProgressModel(
            sources: [sleep(at: now)], calendar: calendar,
            sleepOpportunity: SleepOpportunityModel(storedWeek: saved.last)
        )
        await afterUndo.load(now: now)
        #expect(afterUndo.sleepOpportunity.step == .hidden)
    }

    @Test func anUnworkableWindowCanBeDeclinedWithoutSaving() async {
        var stored: SleepOpportunityModel.StoredWeek?
        let opportunity = SleepOpportunityModel { stored = $0 }
        let model = RecoveryProgressModel(sources: [sleep(at: now)], calendar: calendar, sleepOpportunity: opportunity)
        await model.load(now: now)
        opportunity.review()
        opportunity.schedulingRestrictsSleep()
        opportunity.setPlannedBedtime(now)
        #expect(!opportunity.canConfirm)
        opportunity.noPracticalChange()
        #expect(opportunity.feedback == "You can leave this week as it is.")
        #expect(stored != nil && stored?.window == nil)
    }

    @Test func multipleRecoveryRoutesShareTheWeekDisposition() async {
        let opportunity = SleepOpportunityModel()
        let first = RecoveryProgressModel(sources: [sleep(at: now)], calendar: calendar, sleepOpportunity: opportunity)
        let second = RecoveryProgressModel(sources: [sleep(at: now)], calendar: calendar, sleepOpportunity: opportunity)
        await first.load(now: now)
        opportunity.review()
        opportunity.skip()
        await second.load(now: now)
        #expect(second.sleepOpportunity.step == .hidden)
    }

    @Test func editableOpportunityUsesElapsedMinutesAcrossDaylightSaving() async throws {
        var madrid = calendar
        madrid.timeZone = try #require(TimeZone(identifier: "Europe/Madrid"))
        let reviewDate = CalendarDay(year: 2026, month: 3, day: 28)
            .startDate(in: madrid).addingTimeInterval(12 * 3_600)
        let model = RecoveryProgressModel(sources: [sleep(at: reviewDate)], calendar: madrid)
        await model.load(now: reviewDate)
        let opportunity = model.sleepOpportunity
        opportunity.review()
        opportunity.schedulingRestrictsSleep()
        let bedtime = try #require(madrid.date(from: DateComponents(
            year: 2026, month: 3, day: 29, hour: 3, minute: 15
        )))
        let wake = try #require(madrid.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 7)))
        opportunity.setPlannedBedtime(bedtime)
        opportunity.setFixedWakeUp(wake)
        opportunity.setExtraMinutes(30)
        let preview = try #require(opportunity.preview)
        #expect(preview.fixedWakeUp == wake)
        #expect(bedtime.timeIntervalSince(preview.earlierBedtime) == 30 * 60)
        #expect(madrid.component(.hour, from: preview.earlierBedtime) == 1)
        opportunity.setFitsSchedule(true)
        opportunity.confirm(now: reviewDate)
        #expect(opportunity.preview == preview)
    }
}
