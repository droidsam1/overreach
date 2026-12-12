import Analytics
import Domain
import Foundation
import Testing
@testable import TrainingServices

@Suite("Confirmed marathon return context")
struct PostMarathonReturnTests {
    private struct ProposalFixture {
        let athlete: AthleteProfile
        let record: TrainingRecord
        let interval: PlannedRun
        let nextRace: PlannedRun
        let review: PostMarathonReturnReview
        let now: Date
    }

    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return value
    }()
    private let sunday = CalendarDay(year: 2026, month: 12, day: 6)

    private func day(_ offset: Int) -> CalendarDay { sunday.adding(days: offset, calendar: calendar) }

    private func race(
        _ offset: Int = 0, id: String = "marathon", distance: Double = 42_195, kind: RunActivity.Kind? = .race,
        elapsed: Double? = nil
    ) -> RunActivity {
        RunActivity(id: id, source: .garmin, startedAt: day(offset).startDate(in: calendar),
                    durationSeconds: 14_400, distanceMeters: distance, elapsedSeconds: elapsed, kind: kind)
    }

    private func profile(
        race run: RunActivity, completed: Bool = true, confirmedRoad: Bool = true, extra: [PlannedRun] = []
    ) -> AthleteProfile {
        let event = PlannedRun(day: day(0), purpose: .race,
                               completion: completed ? PlannedRunCompletion(run) : nil,
                               confirmedRoadMarathon: completed && confirmedRoad)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setRunningSchedule([event] + extra)
        return AthleteProfile(goal: goal)
    }

    private func assessment(
        _ profile: AthleteProfile, runs: [RunActivity], on offset: Int,
        checkIns: [CheckIn] = [], restDays: Set<CalendarDay> = []
    ) -> PostMarathonReturn.Assessment? {
        guard let goal = profile.goal else { return nil }
        return PostMarathonReturn.assess(
            .init(goal: goal, runs: runs, checkIns: checkIns, restDays: restDays),
            today: day(offset), now: day(offset).startDate(in: calendar).addingTimeInterval(86_000), calendar: calendar
        )
    }

    private func proposalFixture() throws -> ProposalFixture {
        let run = race()
        let interval = PlannedRun(day: day(4), purpose: .intervals, durationMinutes: 45)
        let previousEasy = RunActivity(id: "easy", source: .garmin, startedAt: day(-21).startDate(in: calendar),
                                       durationSeconds: 3_600, distanceMeters: 8_000, kind: .training)
        let easyPlan = PlannedRun(day: day(-21), purpose: .easy, completion: PlannedRunCompletion(previousEasy))
        let nextRace = PlannedRun(day: day(6), purpose: .race, distanceMeters: 10_000)
        let athlete = profile(race: run, extra: [interval, easyPlan, nextRace])
        let checkIns = [CheckIn(day: day(1), soreness: 3), CheckIn(day: day(2), soreness: 1,
                               legResponse: .normal)]
        let record = TrainingRecord(sessions: [], exercises: [], settings: [:], runs: [run, previousEasy],
                                    checkIns: checkIns)
        let now = day(2).startDate(in: calendar).addingTimeInterval(86_000)
        let review = try #require(record.postMarathonReturnReview(
            profile: athlete, today: day(2), now: now, calendar: calendar
        ))
        return ProposalFixture(athlete: athlete, record: record, interval: interval, nextRace: nextRace,
                               review: review, now: now)
    }

    @Test func confirmsOnlyLinkedRoadMarathonAndExcludesOtherEvents() {
        let run = race()
        let confirmed = profile(race: run)
        #expect(assessment(confirmed, runs: [run], on: 0) != nil)
        #expect(assessment(confirmed, runs: [run], on: 0)?.finishTimingKnown == false)
        let timed = race(elapsed: 14_400)
        #expect(assessment(profile(race: timed), runs: [timed], on: 0)?.finishTimingKnown == true)
        #expect(assessment(confirmed, runs: [race(distance: 30_000)], on: 0) == nil)
        #expect(assessment(confirmed, runs: [race(id: "unlinked", kind: .training)], on: 0) == nil)
        #expect(assessment(profile(race: run, completed: false), runs: [run], on: 0) == nil)
        #expect(assessment(profile(race: run, confirmedRoad: false), runs: [run], on: 0) == nil)
        #expect(assessment(confirmed, runs: [], on: 0) == nil)
    }

    @Test func windowUsesFinishDayAndStopsAfterDaySeven() {
        let run = race()
        let profile = profile(race: run)
        #expect(assessment(profile, runs: [run], on: 0)?.dayNumber == 0)
        #expect(assessment(profile, runs: [run], on: 7)?.dayNumber == 7)
        #expect(assessment(profile, runs: [run], on: 8) == nil)
        #expect(assessment(profile, runs: [run], on: -1) == nil)
    }

    @Test func unknownTimingUsesFinishDayForThe48HourOption() throws {
        let run = race()
        let confirmed = profile(race: run)
        let early = try #require(assessment(confirmed, runs: [run], on: 1))
        #expect(early.finishTimingKnown == false)
        #expect(early.elapsedHours == 24)
        #expect(early.options == [.comfortableWalkOrRest])
        let later = try #require(assessment(confirmed, runs: [run], on: 2))
        #expect(later.elapsedHours == 48)
    }

    @Test func earlyAndLaterOptionsRespectRestAndSymptoms() throws {
        let run = race()
        let profile = profile(race: run)
        #expect(assessment(profile, runs: [run], on: 1)?.options == [.comfortableWalkOrRest])
        #expect(assessment(profile, runs: [run], on: 3)?.options == [.comfortableWalkOrRest])
        let settling = [CheckIn(day: day(2), soreness: 3), CheckIn(day: day(3), soreness: 1,
                                                                   legResponse: .normal)]
        #expect(assessment(profile, runs: [run], on: 3, checkIns: settling)?.options == [
            .familiarEasy(minutes: nil), .comfortableWalkOrRest
        ])
        #expect(assessment(profile, runs: [run], on: 3, restDays: [day(3)])?.options == [.restDay])
        #expect(assessment(profile, runs: [run], on: 3,
                           checkIns: [CheckIn(day: day(2), isSick: true)])?.options == [.restDay])
        let pain = LocalizedPain(zone: .knee, limitsMovement: true)
        #expect(assessment(profile, runs: [run], on: 3,
                           checkIns: [CheckIn(day: day(3), localizedPain: pain)])?.options == [.restDay])
    }

    @Test func reportsUpcomingQualityRunConflict() throws {
        let run = race()
        let intervals = PlannedRun(day: day(4), purpose: .intervals, durationMinutes: 45)
        let athlete = profile(race: run, extra: [intervals])
        let result = try #require(assessment(athlete, runs: [run], on: 2))
        #expect(result.conflicts == [.hardRun(id: intervals.id, day: day(4), purpose: .intervals)])
        let daySeven = PlannedRun(day: day(7), purpose: .intervals, durationMinutes: 45)
        let dayEight = PlannedRun(day: day(8), purpose: .intervals, durationMinutes: 45)
        let boundaryProfile = profile(race: run, extra: [daySeven, dayEight])
        let boundary = try #require(assessment(boundaryProfile, runs: [run], on: 2))
        #expect(boundary.conflicts.contains(.hardRun(id: daySeven.id, day: day(7), purpose: .intervals)))
        #expect(!boundary.conflicts.contains(.hardRun(id: dayEight.id, day: day(8), purpose: .intervals)))
    }

    @Test func reportsUpcomingLowerBodyRoutine() throws {
        let run = race()
        let lowerExercise = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        let routine = Routine(name: "Legs", exerciseIDs: [lowerExercise.id])
        let assignment = PlannedStrength(day: day(4), routineID: routine.id)
        var goal = TrainingGoal(kind: .hybrid)
        let event = PlannedRun(day: day(0), purpose: .race, completion: PlannedRunCompletion(run),
                              confirmedRoadMarathon: true)
        goal.setRunningSchedule([event])
        goal.setStrengthSchedule([assignment])
        let result = try #require(PostMarathonReturn.assess(
            .init(goal: goal, runs: [run], routines: [routine], exercises: [lowerExercise]),
            today: day(2), now: day(2).startDate(in: calendar).addingTimeInterval(86_000), calendar: calendar
        ))
        #expect(result.conflicts == [.lowerBodyStrength(id: assignment.id, day: day(4))])
    }

    @Test func postponementIncludesLowerBodyRoutineButKeepsExplicitRestAndRace() async throws {
        let run = race()
        let leg = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        let routine = Routine(name: "Legs", exerciseIDs: [leg.id])
        let assignment = PlannedStrength(day: day(4), routineID: routine.id)
        let nextRace = PlannedRun(day: day(5), purpose: .race, distanceMeters: 10_000)
        var goal = try #require(profile(race: run, extra: [nextRace]).goal)
        goal.setStrengthSchedule([assignment])
        let result = try #require(PostMarathonReturn.assess(
            .init(goal: goal, runs: [run], routines: [routine], exercises: [leg]), today: day(2),
            now: day(2).startDate(in: calendar).addingTimeInterval(86_000), calendar: calendar
        ))
        let proposal = try #require(PostMarathonReturn.propose(result, goal: goal))
        #expect(proposal.postponedStrength.map(\.id) == [assignment.id])
        #expect(proposal.postponedGoal.scheduledStrength == [PlannedStrength(id: assignment.id, day: day(4))])
        #expect(proposal.postponedGoal.scheduledRuns.contains(nextRace))

        let store = MarathonProfileStore(AthleteProfile(goal: goal))
        let actions = PostMarathonReturnActions(profiles: store)
        try await actions.apply(PostMarathonReturnReview(proposal: proposal), alternative: .postpone)
        let applied = await store.profile()
        #expect(applied.goal?.scheduledStrength == proposal.postponedGoal.scheduledStrength)
        try await actions.apply(PostMarathonReturnReview(proposal: proposal), alternative: .postpone)
        let reapplied = await store.profile()
        #expect(reapplied == applied)
        try await actions.undo()
        let undone = await store.profile()
        #expect(undone.goal == goal)

        let restProtected = try #require(PostMarathonReturn.assess(
            .init(goal: goal, runs: [run], routines: [routine], exercises: [leg], restDays: [day(4)]),
            today: day(2), now: day(2).startDate(in: calendar).addingTimeInterval(86_000), calendar: calendar
        ))
        #expect(restProtected.conflicts.isEmpty)
        #expect(try #require(PostMarathonReturn.propose(restProtected, goal: goal)).postponedStrength.isEmpty)
    }

    @Test func easingProposalKeepsIdentityAndCanBeUndone() async throws {
        let fixture = try proposalFixture()
        let athlete = fixture.athlete
        let record = fixture.record
        let interval = fixture.interval
        let nextRace = fixture.nextRace
        let review = fixture.review
        let now = fixture.now
        #expect(review.proposal.easedRuns.first?.id == interval.id)
        #expect(review.proposal.easedRuns.first?.durationMinutes == 20)
        #expect(review.proposal.updatedGoal.scheduledRuns.first(where: { $0.id == interval.id })?.purpose == .easy)
        #expect(review.proposal.updatedGoal.scheduledRuns.first(where: { $0.id == nextRace.id }) == nextRace)
        #expect(review.proposal.postponedRuns.first?.isPostponed == true)
        #expect(review.proposal.postponedGoal.scheduledRuns.first(where: { $0.id == nextRace.id }) == nextRace)

        var restProfile = athlete
        restProfile.restDays = [interval.day]
        let restReview = try #require(record.postMarathonReturnReview(
            profile: restProfile, today: day(2), now: now, calendar: calendar
        ))
        #expect(restReview.proposal.easedRuns.isEmpty)

        let declinedStore = MarathonProfileStore(athlete)
        let declineActions = PostMarathonReturnActions(profiles: declinedStore)
        try await declineActions.decline(review)
        let declined = await declinedStore.profile()
        #expect(declined.declinedWeekReplanKeys?.contains(review.proposal.key) == true)
        #expect(record.postMarathonReturn(profile: declined, today: day(2), now: now, calendar: calendar) == nil)
        #expect(record.postMarathonReturnReview(profile: declined, today: day(2), now: now,
                                                calendar: calendar) == nil)

        let store = MarathonProfileStore(athlete)
        let actions = PostMarathonReturnActions(profiles: store)
        try await actions.apply(review)
        let changed = await store.profile()
        #expect(record.postMarathonReturn(profile: changed, today: day(2), now: now, calendar: calendar) == nil)
        let backup = try BackupCodec.encode(BackupDocument(createdAt: now, profile: changed))
        let restoredBackup = try BackupCodec.decode(backup).profile
        #expect(restoredBackup.postMarathonReturnHandledFinishDay == day(0))
        #expect(restoredBackup.postMarathonReturnUndo?.applies(to: restoredBackup.goal) == true)
        try await actions.apply(review)
        #expect(await store.profile() == changed)
        try await actions.undo()
        let restored = await store.profile()
        #expect(restored.goal == athlete.goal)
        #expect(record.postMarathonReturn(profile: restored, today: day(2), now: now, calendar: calendar) != nil)

        let postponeStore = MarathonProfileStore(athlete)
        let postponeActions = PostMarathonReturnActions(profiles: postponeStore)
        try await postponeActions.apply(review, alternative: .postpone)
        let postponed = await postponeStore.profile()
        #expect(postponed.goal?.scheduledRuns.first(where: { $0.id == interval.id })?.isPostponed == true)
        #expect(postponed.goal?.scheduledRuns.first(where: { $0.id == nextRace.id }) == nextRace)
        try await postponeActions.undo()
        #expect(await postponeStore.profile().goal == athlete.goal)
    }
}

private actor MarathonProfileStore: ProfileRepository {
    private var stored: AthleteProfile
    init(_ profile: AthleteProfile) { stored = profile }
    func profile() -> AthleteProfile { stored }
    func save(_ profile: AthleteProfile) { stored = profile }
}
