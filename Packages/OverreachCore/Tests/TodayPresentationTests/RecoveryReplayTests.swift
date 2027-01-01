import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation
import WorkoutPresentation

private struct RecoverySource: MetricsSource {
    let kind = DataSourceKind.garmin
    let days: [DailyMetrics]
    let activities: [RunActivity]

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        days.filter { range.contains($0.day) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        activities.filter { (start...end).contains($0.startedAt) }
    }
}

@MainActor
private final class ReplayDraftStore: WorkoutDraftStore {
    var data: Data?
    func readDraft() -> Data? { data }
    func writeDraft(_ data: Data?) { self.data = data }
}

@MainActor
struct RecoveryReplayTests {
    private let now = Date(timeIntervalSince1970: 1_795_093_200)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    enum Signal: String, CaseIterable {
        case usual, single, sustained, pulse, short, tired, both, missing, gap, mixed, sick, warning, heavy
    }

    @Test(arguments: Signal.allCases, [false, true])
    func replay(_ signal: Signal, runDay: Bool) async throws {
        let (model, store) = try await loadedToday(signal, runDay: runDay)
        print(signal, runDay, model.heroTitle, model.heroReason, model.runOffer?.reason ?? "—")
        print(model.nextAction.title ?? "—", model.readinessLines.map(\.text))
        try await checkAction(model, signal: signal, runDay: runDay, store: store)
    }

    /// Five hours of sleep on a scheduled squat day, handed to the workout with the arguments `RootView` passes.
    @Test(arguments: [true, false])
    func shortSleepLightChoiceReachesTheSavedDraft(light: Bool) async throws {
        let (today, store) = try await loadedToday(.short, runDay: false)
        guard case let .startStrength(routine) = today.nextAction else {
            Issue.record("Expected a scheduled lift")
            return
        }
        #expect(today.offersLightLiftChoice(for: routine))
        let draft = ReplayDraftStore()
        let first = workoutModel(store, draft: draft)
        await start(routine, from: today, in: first)
        let preview = try #require(first.routinePreview)
        #expect(preview.isLightChoice)
        #expect(!first.isSessionActive)
        #expect(draft.data == nil)
        first.startPreviewedRoutine(adapted: light)

        let resumed = workoutModel(store, draft: draft)
        await resumed.load()
        await resumed.resumeSavedWorkout()
        resumed.autoAdjustPendingSets = true
        let exercise = try #require(resumed.exercises.first)
        #expect(exercise.target == first.exercises.first?.target)
        #expect(exercise.workingSets.count == 4)
        let weight = light ? 90 : 97.5
        #expect(exercise.target.sets.allSatisfy {
            $0.weightKg == weight && $0.reps == 8 && $0.targetRPE == (light ? 6 : 9)
        })
        #expect(exercise.workingSets.allSatisfy { $0.weightKg == weight && $0.reps == 8 })

        // Two easy sets raise the original target but never the accepted light one.
        for set in exercise.workingSets.prefix(2) {
            resumed.setEffort(5, for: set.id, in: exercise.id)
            resumed.setDone(true, set: set.id, in: exercise.id)
        }
        let row = resumed.nextSetAdjustment(for: exercise.id)
        #expect(row?.title.contains("100 kg") == (light ? nil : true))
        let pending = try #require(resumed.exercises.first).workingSets.dropFirst(2)
        #expect(pending.allSatisfy { $0.weightKg == weight } == light)
    }

    @Test func amberLiftDoesNotPreviewVolumeTrial() async throws {
        let (today, store) = try await loadedToday(.short, runDay: false)
        guard case let .startStrength(routine) = today.nextAction else {
            Issue.record("Expected a scheduled lift")
            return
        }
        let exercise = try #require(routine.exerciseIDs.first)
        var profile = await store.profile()
        let day = CalendarDay(now, calendar: calendar)
        profile.declaredBlocks = [.init(focus: .strength, start: day, plannedWeeks: 3,
                                        isDeclared: true, routineIDs: [routine.id])]
        var goal = TrainingGoal(kind: .strength)
        goal.setStrengthSchedule([.init(day: day, routineID: routine.id)])
        profile.goal = goal
        try await store.save(profile)
        await today.load(now: now)
        today.setShowsOptionalStrength(true)
        let baseline = try #require(today.strengthOption)
        let variant = TrainingBlock.RoutineVariant(routineID: routine.id, reason: .volumeExperiment,
                                                    exercises: [.init(exerciseID: exercise, workingSets: 5)])
        profile.declaredBlocks[0].weekAdjustments = [.init(week: 1, routineVariants: [variant])]
        try await store.save(profile)
        await today.load(now: now)
        today.setShowsOptionalStrength(true)
        #expect(today.strengthOption == baseline)
        #expect(today.offersLightLiftChoice(for: routine))
    }

    @Test(arguments: [Signal.usual, .heavy, .sick, .warning])
    func lightChoiceIsNotOffered(_ signal: Signal) async throws {
        // Symptoms are reported after a short night, so only they withhold the offer.
        let symptoms = signal == .sick || signal == .warning
        let (today, store) = try await loadedToday(symptoms ? .short : .usual, runDay: false, report: signal)
        let routine = try #require(await store.allRoutines().first { $0.name == "A" })
        #expect(!today.offersLightLiftChoice(for: routine))
        guard signal == .usual || signal == .heavy else { return }
        #expect(today.nextAction == .startStrength(routine))
        let workout = workoutModel(store, draft: ReplayDraftStore())
        await start(routine, from: today, in: workout)
        #expect(workout.routinePreview == nil)
        let target = try #require(workout.exercises.first?.target.sets.first)
        #expect(target.targetRPE == (signal == .heavy ? 8 : 9))
    }

    /// Amber with heavy legs and nowhere to move the session: the RPE 8 cap stands and no light choice competes.
    @Test func heavyLegCapWithholdsTheLightChoice() async throws {
        let (today, store) = try await loadedToday(.short, runDay: false, report: .heavy, onlySquats: true)
        let routine = try #require(await store.allRoutines().first { $0.name == "A" })
        #expect(today.readiness.level == .amber)
        #expect(today.nextAction == .startStrength(routine))
        #expect(today.rotationRPECap(for: routine) == 8)
        #expect(!today.offersLightLiftChoice(for: routine))
        let workout = workoutModel(store, draft: ReplayDraftStore())
        await start(routine, from: today, in: workout)
        #expect(workout.routinePreview == nil)
        #expect(workout.exercises.first?.target.sets.allSatisfy { $0.targetRPE == 8 } == true)
    }

    private func loadedToday(
        _ signal: Signal, runDay: Bool, report reported: Signal? = nil, onlySquats: Bool = false
    ) async throws -> (TodayModel, TestStore) {
        let reported = reported ?? signal
        let today = CalendarDay(now, calendar: calendar)
        let days = metrics(signal, today: today)
        let (store, run) = try await history(runDay: runDay, onlySquats: onlySquats)
        // No lighter session to swap with, and tomorrow is a rest day, so it cannot be postponed either.
        if onlySquats {
            var profile = try await store.profile()
            profile.restDays = [today.adding(days: 1, calendar: calendar)]
            try await store.save(profile)
        }
        let source = RecoverySource(days: signal == .missing ? [] : days, activities: [run])
        let report = CheckIn(day: today, isSick: reported == .sick, energy: reported == .tired ? 1 : 4,
                             context: .init(question: .symptoms, answer: .skipped),
                             exerciseWarningSigns: reported == .warning,
                             legResponse: reported == .heavy ? .heavy : .normal)
        let model = TodayModel(
            sources: [source], checkIns: CheckInStore(signal == .missing ? [] : [report]),
            profiles: store, workouts: store, exercises: store, routines: store, progression: store,
            calendar: calendar, format: Format(locale: Locale(identifier: "en_US"))
        )
        await model.load(now: now)
        return (model, store)
    }

    private func workoutModel(_ store: TestStore, draft: ReplayDraftStore) -> WorkoutModel {
        let date = now
        return WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                            draftStore: draft, clock: { date })
    }

    private func start(_ routine: Routine, from today: TodayModel, in workout: WorkoutModel) async {
        await workout.start(
            routine, startsFromRotationHistory: today.startsFromRotationHistory(routine),
            rotationCap: today.rotationCap(for: routine),
            offerLightChoice: today.offersLightLiftChoice(for: routine)
        )
    }

    private func metrics(_ signal: Signal, today: CalendarDay) -> [DailyMetrics] {
        (0...28).map { offset in
            var day = DailyMetrics(day: today.adding(days: -offset, calendar: calendar), sources: [.garmin])
            let reference: Double = offset.isMultiple(of: 2) ? 45 : 65
            let lowWeek = [.sustained, .pulse, .both, .mixed, .gap].contains(signal)
            day.hrvRMSSDMs = offset < 7 ? (lowWeek ? 35 : 55) : reference
            if offset == 0 && signal == .single { day.hrvRMSSDMs = 35 }
            if signal == .gap && offset < 5 { day.hrvRMSSDMs = nil }
            if signal == .mixed && offset < 5 {
                day.hrvSDNNMs = day.hrvRMSSDMs
                day.hrvRMSSDMs = nil
            }
            day.restingHeartRate = offset == 0 && signal == .pulse ? 59 : 50
            day.sleepSeconds = offset == 0 && [.short, .both].contains(signal) ? 18_000 : 28_800
            return day
        }
    }

    private func checkAction(_ model: TodayModel, signal: Signal, runDay: Bool, store: TestStore) async throws {
        switch signal {
        case .warning, .sick:
            #expect(model.nextAction == .rest)
            #expect(model.runOffer == nil)
            #expect(model.symptomAdviceNotice == HealthAdviceText.disclaimer)
            #expect((model.symptomUrgencyDetail != nil) == (signal == .warning))
            if signal == .warning {
                #expect(model.heroTitle.contains("seek medical advice"))
                #expect(model.heroReason.contains("seek emergency help now"))
            }
            return
        case .both, .pulse:
            #expect(model.nextAction == .rest)
            #expect(model.readinessLines.count == 2)
            #expect(model.heroReason.contains("7 of 7"))
            #expect(model.heroReason.contains(signal == .pulse ? "Resting HR 9 bpm" : "Short sleep: 5"))
            #expect(model.heroTitle.contains("RPE 6"))
            #expect(model.runOffer == nil)
            return
        case .missing:
            #expect(model.readiness.level == .unknown)
            #expect(model.nextAction == .connectHealth)
            #expect(model.runOffer == nil)
            return
        case .sustained, .short, .tired:
            #expect(model.readiness.level == .amber)
            if signal != .tired || !runDay {
                #expect(model.heroReason == model.readinessSummary)
            }
            #expect(!model.heroReason.isEmpty)
        default:
            #expect(model.readiness.level == .green)
            if signal == .gap || signal == .mixed {
                #expect(model.heroReason == model.hrvCoverageNote)
                #expect(model.heroReason.contains("comparable"))
                #expect(model.readiness.hrvCoverage?.canCompare == false)
            }
        }
        if runDay {
            if signal == .tired {
                #expect(model.nextAction == .train)
                #expect(model.runOffer == nil)
                #expect(model.heroTitle == "Keep it easy today.")
                #expect(model.runningOption?.context?.contains("Energy was 1/5") == true)
                #expect(model.heroReason.contains("No active HRV, resting pulse or sleep change"))
            } else {
                #expect(model.nextAction == .runEasy(minutes: 15))
                let offer = try #require(model.runOffer)
                #expect(offer.reason.contains("projected for tomorrow"))
                #expect(!offer.reason.contains("fresh"))
                #expect(offer.reason.contains("reported heavy legs") == (signal == .heavy))
                #expect(model.runningOption?.context?.contains(offer.reason) == true)
            }
            return
        }
        guard case let .startStrength(routine) = model.nextAction else {
            Issue.record("Expected squat entry for \(signal)")
            return
        }
        #expect(routine.name == "A")
        try await checkSets(model, routine: routine, store: store, signal: signal)
    }

    private func checkSets(_ model: TodayModel, routine: Routine, store: TestStore, signal: Signal) async throws {
        let cap = model.rotationCap(for: routine)
        #expect(cap?.maximumRPE == (signal == .heavy ? 8 : nil))
        let date = now
        for effort in [5.0, 9, 10] {
            let workout = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                                       clock: { date })
            await workout.start(routine, rotationCap: cap)
            let exercise = try #require(workout.exercises.first)
            let target = try #require(exercise.target.sets.first)
            let capped = signal == .heavy
            #expect(target.weightKg == 97.5)
            #expect(target.targetRPE == (capped ? 8 : 9))
            #expect(target.reps == 8)
            #expect(exercise.workingSets.count == 4)
            for (index, set) in exercise.workingSets.prefix(2).enumerated() {
                workout.setEffort(effort, for: set.id, in: exercise.id)
                workout.setDone(true, set: set.id, in: exercise.id)
                let row = workout.nextSetAdjustment(for: exercise.id)
                print(signal, target, effort, index + 1, row?.title ?? "—", row?.detail ?? "—")
                if effort == 10 {
                    #expect(row?.title.contains("90 kg") == true)
                    #expect(row?.detail?.contains("RPE 10") == true)
                } else if effort == 5 && index == 1 && !capped {
                    #expect(row?.title.contains("100 kg") == true)
                } else {
                    #expect(row == nil)
                }
            }
        }
    }

    private func history(runDay: Bool, onlySquats: Bool = false) async throws -> (TestStore, RunActivity) {
        let squat = Exercise(name: "Back Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
        let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)
        let routines = ["A", "B", "C", "D"].map { name in
            let id = onlySquats || name == "A" || name == "C" ? squat.id : bench.id
            return Routine(name: name, exerciseIDs: [id], prescriptions: [
                RoutinePrescription(exerciseID: id, scheme: .linearLoad(sets: 4, reps: 8, targetRPE: 9))
            ])
        }
        let sessions = (routines + routines).enumerated().map { index, routine in
            let gap = (7 - index) * 2 + (runDay ? 1 : 2)
            let start = now.addingTimeInterval(-Double(gap) * 86_400)
            let weight = 82.5 + Double(index) * 2.5
            // Eight sets make every session leg-heavy.
            let sets = (0..<(onlySquats ? 8 : 4)).map { _ in WorkoutSet(weightKg: weight, reps: 7, rpe: 7) }
            return StrengthSession(
                name: routine.name, startedAt: start, endedAt: start.addingTimeInterval(3_600),
                entries: [ExerciseEntry(exerciseID: routine.exerciseIDs[0], sets: sets)],
                routineID: routine.id
            )
        }
        let store = TestStore(exercises: [squat, bench], sessions: sessions, routines: routines)
        try await store.save(AthleteProfile())
        let run = RunActivity(
            id: "easy", source: .garmin, startedAt: now.addingTimeInterval(runDay ? -345_600 : -108_000),
            durationSeconds: 1_800, distanceMeters: 4_000, aerobicTrainingEffect: 2
        )
        return (store, run)
    }
}
