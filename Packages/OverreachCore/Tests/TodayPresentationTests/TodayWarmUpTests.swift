import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation

@MainActor
@Suite("Today warm-up check-in eligibility")
struct TodayWarmUpTests {
    private let now = Date(timeIntervalSince1970: 1_795_093_200)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }

    enum Schedule: CaseIterable {
        case projected, assigned, undated, torso, completed
    }

    enum Recovery {
        case favourable, deviations, shortNight, shortWeek, incompatibleHrv, missingHrv, staleHrv
    }

    private func load(
        _ schedule: Schedule = .projected, checkIns: CheckInStore = CheckInStore(),
        metrics: Recovery = .favourable, feedback: RotationFeedback = RotationFeedback()
    ) async throws -> TodayModel {
        let squat = Exercise(name: "Back squat", primaryMuscles: [.quadriceps], equipment: .barbell)
        let bench = Exercise(name: "Bench press", primaryMuscles: [.chest], equipment: .barbell)
        let legs = schedule == .torso ? bench : squat
        let first = Routine(name: "A", exerciseIDs: [legs.id])
        let second = Routine(name: "B", exerciseIDs: [bench.id])
        let done = schedule == .completed
        let routines = [first, second]
        let sequence = routines + routines + (done ? [first] : [])
        let sessions = sequence.enumerated().map { index, routine in
            let days = (sequence.count - index) * 2 + (schedule == .undated && index.isMultiple(of: 2) ? 1 : 0)
            let started = now.addingTimeInterval(done && index == sequence.count - 1 ? -7_200 : -Double(days) * 86_400)
            return StrengthSession(
                name: routine.name, startedAt: started, endedAt: started.addingTimeInterval(3_600),
                entries: [ExerciseEntry(exerciseID: routine.exerciseIDs[0], sets: Array(
                    repeating: WorkoutSet(weightKg: 90, reps: 5, rpe: 7), count: 3
                ))], routineID: routine.id
            )
        }
        let store = TestStore(exercises: [squat, bench], sessions: sessions, routines: routines)
        if schedule == .assigned {
            var goal = TrainingGoal(kind: .hybrid)
            goal.setStrengthSchedule([PlannedStrength(day: today, routineID: first.id)])
            try await store.save(AthleteProfile(goal: goal))
        }
        let source = WarmUpSource(now: now, calendar: calendar, recovery: metrics)
        let model = TodayModel(
            sources: [source], checkIns: checkIns, profiles: store, workouts: store, exercises: store,
            routines: store, rotationFeedback: feedback, calendar: calendar,
            format: Format(locale: Locale(identifier: "en_US"))
        )
        await model.load(now: now)
        return model
    }

    @Test(arguments: Schedule.allCases)
    func onlyAnActionableSessionPrompts(schedule: Schedule) async throws {
        let model = try await load(schedule)
        let eligible = schedule == .projected || schedule == .assigned
        #expect(model.shouldAskLegResponse == eligible)
        #expect((model.makeCheckInModel(now: now)?.legResponseQuestionTitle != nil) == eligible)
        if schedule == .undated {
            model.setShowsOptionalStrength(true)
            #expect(model.shouldAskLegResponse)
            #expect(model.makeCheckInModel(now: now)?.legResponseQuestionTitle != nil)
            model.setShowsOptionalStrength(false)
            #expect(!model.shouldAskLegResponse)
        }
    }

    @Test(arguments: [CheckIn.LegResponse.normal, .heavy, .limited, .notWarmedUp, .skipped])
    func aSavedResponseAffectsOnlyTheAppropriateDecision(response: CheckIn.LegResponse) async throws {
        let store = CheckInStore()
        let feedback = RotationFeedback()
        feedback.setEnabled(true)
        let model = try await load(checkIns: store, feedback: feedback)
        model.recordRotationFeedbackShown(.warmUpQuestion)
        let sheet = try #require(model.makeCheckInModel(now: now))
        #expect(sheet.legResponse == nil)
        sheet.legResponse = response
        #expect(await sheet.save())
        model.recordWarmUpQuestionSaved(sheet)
        await model.load(now: now)
        #expect(model.checkIn?.legResponse == response)
        #expect(!model.shouldAskLegResponse)
        #expect(model.readinessLevel == .green)
        switch response {
        case .normal, .notWarmedUp, .skipped:
            #expect(model.rotationExplanation.first == "Keep A as planned.")
        case .heavy:
            #expect(model.rotationExplanation.first?.contains("cap the targets at RPE 8") == true)
        case .limited:
            #expect(model.nextAction == .rest)
        }
        let skipped = response == .notWarmedUp || response == .skipped
        #expect(feedback.recentEntries.first?.choice == (skipped ? .skipped : .answered))
    }

    @Test func aStaleAnswerAndAnUnansweredSaveLeaveMovementUnknown() async throws {
        let yesterday = today.adding(days: -1, calendar: calendar)
        let checkIns = CheckInStore([CheckIn(day: yesterday, legResponse: .limited)])
        let feedback = RotationFeedback()
        feedback.setEnabled(true)
        let model = try await load(checkIns: checkIns, feedback: feedback)
        #expect(model.shouldAskLegResponse)
        #expect(model.checkIn?.legResponse == nil)
        model.recordRotationFeedbackShown(.warmUpQuestion)
        let sheet = try #require(model.makeCheckInModel(now: now))
        sheet.note = "Training as usual last week"
        #expect(await sheet.save())
        model.recordWarmUpQuestionSaved(sheet)
        await model.load(now: now)
        #expect(model.checkIn?.legResponse == nil)
        #expect(model.shouldAskLegResponse)
        #expect(feedback.recentEntries.count == 1)
        #expect(feedback.recentEntries.first?.choice == nil)
    }

    @Test func warningAlreadyReportedHidesWarmUpEvenWhenEditingAnExistingAnswer() async throws {
        let warning = CheckIn(day: today, exerciseWarningSigns: true, legResponse: .normal)
        let feedback = RotationFeedback()
        feedback.setEnabled(true)
        let model = try await load(checkIns: CheckInStore([warning]), feedback: feedback)
        #expect(!model.shouldAskLegResponse)
        #expect(model.nextAction == .rest)
        #expect(model.readiness.reasons == [.exerciseWarningSigns])
        #expect(model.makeCheckInModel(now: now)?.legResponseQuestionTitle == nil)
        model.recordRotationFeedbackShown(.warmUpQuestion)
        #expect(feedback.recentEntries.isEmpty)
    }

    @Test func feedbackRecordingAndRatingsRequireOptIn() async throws {
        let feedback = RotationFeedback()
        let model = try await load(feedback: feedback)
        model.recordRotationFeedbackShown(.warmUpQuestion)
        let sheet = try #require(model.makeCheckInModel(now: now))
        sheet.legResponse = .normal
        model.recordWarmUpQuestionSaved(sheet)
        #expect(feedback.recentEntries.isEmpty)

        feedback.setEnabled(true)
        model.recordRotationFeedbackShown(.warmUpQuestion)
        let entry = try #require(feedback.recentEntries.first)
        feedback.rate(.unnecessary, for: entry.id)
        #expect(feedback.recentEntries.first?.usefulness == .unnecessary)
        feedback.setEnabled(false)
        feedback.rate(.useful, for: entry.id)
        feedback.setEnabled(true)
        #expect(feedback.recentEntries.isEmpty)
    }

    @Test func normalMovementDoesNotDismissUnusualHrvAndRestingHeartRate() async throws {
        let baseline = try await load(metrics: .deviations)
        let normal = CheckInStore([CheckIn(day: today, legResponse: .normal)])
        let model = try await load(checkIns: normal, metrics: .deviations)
        #expect(model.readinessLevel == baseline.readinessLevel)
        #expect(model.readiness.reasons == baseline.readiness.reasons)
        #expect(model.readiness.hrvInput?.outcome == .below)
        #expect(model.readiness.input(.restingHeartRate)?.outcome == .above)
        #expect(model.nextAction == .checkIn)
        #expect(!model.shouldAskLegResponse)
        #expect(model.makeCheckInModel(now: now)?.contextQuestionTitle != nil)
    }

    @Test(arguments: [Recovery.shortNight, .shortWeek, .incompatibleHrv, .missingHrv, .staleHrv])
    func recoveryDataDoesNotSupplyAFunctionalAnswer(recovery: Recovery) async throws {
        let model = try await load(metrics: recovery)
        #expect(model.shouldAskLegResponse)
        #expect(model.checkIn?.legResponse == nil)
        #expect(model.makeCheckInModel(now: now)?.legResponse == nil)
        switch recovery {
        case .shortNight, .shortWeek:
            #expect(model.readiness.reasons == [.shortSleep(hours: 5)])
        case .incompatibleHrv, .missingHrv, .staleHrv:
            let expected: ReadinessInputStatus = switch recovery {
            case .incompatibleHrv: .buildingBaseline
            case .staleHrv: .stale
            default: .missing
            }
            #expect(model.readiness.hrvInput?.status == expected)
            #expect(model.readiness.hrvInput?.outcome == nil)
        default:
            Issue.record("Unexpected recovery fixture")
        }
    }
}

private struct WarmUpSource: MetricsSource {
    let kind = DataSourceKind.garmin
    let now: Date
    let calendar: Calendar
    let recovery: TodayWarmUpTests.Recovery

    func isAvailable() async -> Bool { true }

    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        let today = CalendarDay(now, calendar: calendar)
        return (0...26).map { offset in
            let day = today.adding(days: -offset, calendar: calendar)
            var metrics = DailyMetrics(day: day, sources: [kind])
            let short = recovery == .shortWeek && offset < 7 || recovery == .shortNight && offset == 0
            metrics.sleepSeconds = (short ? 5 : 8) * 3_600
            metrics.restingHeartRate = recovery == .deviations && offset == 0 ? 59 : 50
            if recovery == .incompatibleHrv && offset < 7 {
                metrics.hrvSDNNMs = 35
            } else if recovery != .missingHrv && (recovery != .staleHrv || offset >= 10) {
                metrics.hrvRMSSDMs = recovery == .deviations && offset < 7 ? 35 : 55
            }
            return metrics
        }.filter { range.contains($0.day) }
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        [20.0, 7 * 24].map { hours in
            RunActivity(
                id: "run-\(hours)", source: .garmin, startedAt: now.addingTimeInterval(-hours * 3_600),
                durationSeconds: 1_800, distanceMeters: 4_000, aerobicTrainingEffect: 2
            )
        }.filter { (start...end).contains($0.startedAt) }
    }
}
