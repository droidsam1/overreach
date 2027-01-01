import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation
import WorkoutPresentation

@MainActor
@Suite("Today rotation after a recorded run")
struct TodayRotationAdjustmentTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()
    private let now = Date(timeIntervalSince1970: 1_795_093_200)
    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }
    private let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let bench = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)

    private func history(
        allHeavy: Bool = false, templates: Bool = true, torsoFirst: Bool = false,
        variableRest: Bool = false, repeatC: Bool = false, completedToday: Bool = false,
        torsoWithLegs: Bool = false
    ) -> (TestStore, [Routine]) {
        let routines = ["A", "B", "C", "D"].enumerated().map { index, name in
            if index == 0, torsoWithLegs {
                return Routine(name: "Torso + accessories", exerciseIDs: [bench.id, squat.id])
            }
            let heavy = allHeavy || (torsoFirst ? index == 1 : index < 2)
            return Routine(name: name, exerciseIDs: [heavy ? squat.id : bench.id])
        }
        var cycle = routines + routines
        if repeatC { cycle[cycle.count - 1] = routines[2] }
        if completedToday { cycle.append(routines[0]) }
        let sessions = cycle.enumerated().map { index, routine in
            let baseGap = (cycle.count - index) * 2 + (variableRest && index.isMultiple(of: 2) ? 1 : 0)
            let start = now.addingTimeInterval(index == cycle.count - 1 && completedToday
                ? -3_600 : -Double(baseGap) * 86_400)
            return StrengthSession(
                name: routine.name, startedAt: start, endedAt: start.addingTimeInterval(3_600),
                entries: routine.exerciseIDs.map {
                    ExerciseEntry(exerciseID: $0, sets: (0..<3).map { _ in
                        WorkoutSet(weightKg: 100, reps: 5, rpe: 7)
                    })
                }, routineID: templates ? routine.id : nil
            )
        }
        return (TestStore(exercises: [squat, bench], sessions: sessions, routines: templates ? routines : []), routines)
    }

    private func load(
        _ store: TestStore, at date: Date? = nil, hard: Bool = true,
        hoursSinceStart: Double = 30, hasEarlierRun: Bool = true, effortKnown: Bool = true,
        dismissed: CalendarDay? = nil,
        checkIns: (any CheckInRepository)? = nil,
        saveDismissal: @escaping @MainActor (CalendarDay) -> Void = { _ in },
        feedback: RotationFeedback = RotationFeedback()
    ) async -> TodayModel {
        let date = date ?? now
        let run = RunActivity(
            id: "recent", source: .garmin, name: "Park run",
            startedAt: now.addingTimeInterval(-hoursSinceStart * 3_600), durationSeconds: 1_800,
            distanceMeters: 4_000, elevationLossMeters: 25, aerobicTrainingEffect: effortKnown ? (hard ? 4.2 : 2) : nil
        )
        let earlier = RunActivity(
            id: "earlier", source: .garmin, startedAt: now.addingTimeInterval(-7 * 86_400),
            durationSeconds: 1_800, distanceMeters: 4_000
        )
        let runs = hasEarlierRun ? [earlier, run] : [run]
        let model = TodayModel(
            sources: [RotationRunSource(day: CalendarDay(date, calendar: calendar), runs: runs)],
            checkIns: checkIns, profiles: store, workouts: store, exercises: store, routines: store,
            dismissedRotationDay: dismissed, saveDismissedRotationDay: saveDismissal,
            rotationFeedback: feedback, calendar: calendar, format: Format(locale: Locale(identifier: "en_US"))
        )
        await model.load(now: date)
        return model
    }

    @Test func variableRestUsesRecentRunOnlyAfterRequestingStrength() async throws {
        let (store, _) = history(variableRest: true)
        let profile = try await store.profile()
        let sessions = await store.sessions(from: .distantPast, to: now)
        let model = await load(store, hard: false, hoursSinceStart: 20)
        #expect(model.nextAction == .runEasy(minutes: 30))
        #expect(model.pendingRotationSummary == "Next in your rotation: A")
        #expect(model.rotationExplanation.isEmpty)
        #expect(model.rotationOffer == nil)
        #expect(model.canRequestStrengthOption)
        #expect(model.optionalStrengthRunAdvice.isEmpty)

        model.setShowsOptionalStrength(true)
        #expect(model.optionalStrengthRunAdvice.first == "Keep A as planned.")
        #expect(model.optionalStrengthRunAdvice.contains { $0.contains("Park run") })
        #expect(model.rotationOffer == nil)
        #expect(model.scheduledStrengthToday == nil)

        model.setShowsOptionalStrength(false)
        #expect(model.optionalStrengthRunAdvice.isEmpty)
        #expect(try await store.profile() == profile)
        #expect(await store.sessions(from: .distantPast, to: now).map(\.id) == sessions.map(\.id))
    }

    @Test func repeatedSlotUsesTheAthletesChoiceWithoutReordering() async throws {
        let (store, _) = history(repeatC: true)
        let model = await load(store)
        #expect(model.nextAction == .runEasy(minutes: 30))
        #expect(model.pendingRotationSummary == nil)
        #expect(model.scheduledStrengthToday == nil)
        model.setShowsOptionalStrength(true)
        let next = try #require(model.strengthChoices.first { $0.title == "B" })
        model.chooseStrengthSession(next.id)

        #expect(model.optionalStrengthRunAdvice.first?.contains("Keep B at the previous load") == true)
        #expect(model.rotationOffer == nil)
        #expect(try await store.profile().rotationAdjustments.isEmpty)
    }

    @Test func aCompletedLiftHidesTheOption() async throws {
        let (store, routines) = history(variableRest: true, completedToday: true)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setStrengthSchedule([PlannedStrength(day: today, routineID: routines[0].id)])
        let profile = AthleteProfile(goal: goal)
        try await store.save(profile)

        let model = await load(store)
        #expect(model.nextAction == .trainedToday)
        #expect(model.scheduledStrengthToday?.status == "Completed")
        #expect(try await store.profile() == profile)
        model.setShowsOptionalStrength(true)
        #expect(!model.canRequestStrengthOption)
        #expect(model.optionalStrengthRunAdvice.isEmpty)
        #expect(model.pendingRotationSummary == nil)
        #expect(model.rotationOffer == nil)
    }

    @Test func aRunTodayLeavesTheStrengthSlotPending() async throws {
        let (store, _) = history(variableRest: true)
        let profile = try await store.profile()
        let model = await load(store, hoursSinceStart: 2)
        #expect(model.nextAction == .trainedToday)
        #expect(!model.canRequestStrengthOption)
        #expect(model.pendingRotationSummary == "Next in your rotation: A")
        #expect(model.scheduledStrengthToday == nil)
        #expect(model.rotationOffer == nil)

        let tomorrow = now.addingTimeInterval(86_400)
        let next = await load(store, at: tomorrow, hoursSinceStart: 2)
        #expect(next.pendingRotationSummary == model.pendingRotationSummary)
        #expect(try await store.profile() == profile)
        next.setShowsOptionalStrength(true)
        #expect(next.optionalStrengthRunAdvice.first?.contains("Keep A at the previous load") == true)
    }

    @Test func heavyButFunctionalLegsKeepAWithAnEffortCap() async throws {
        let (store, routines) = history()
        let answers = CheckInStore()
        let feedback = RotationFeedback()
        feedback.setEnabled(true)
        let model = await load(store, hard: false, checkIns: answers, feedback: feedback)

        #expect(model.shouldAskLegResponse)
        #expect(model.heroRotationFeedbackKind == .warmUpQuestion)
        model.recordRotationFeedbackShown(.warmUpQuestion)
        #expect(model.nextAction == .checkIn)
        let sheet = try #require(model.makeCheckInModel(now: now))
        #expect(sheet.legResponseQuestionTitle == model.heroTitle)
        sheet.legResponse = .heavy
        #expect(await sheet.save())
        model.recordWarmUpQuestionSaved(sheet)
        #expect(feedback.recentEntries.first?.choice == .answered)
        await model.load(now: now)

        #expect(!model.shouldAskLegResponse)
        #expect(model.nextAction == .startStrength(routines[0]))
        #expect(model.rotationRPECap(for: routines[0]) == 8)
        #expect(model.heroReason == "Your legs feel heavy but you can move normally.")
        #expect(model.heroRotationFeedbackKind == .cap)
        model.recordRotationFeedbackShown(.cap)
        model.recordRotationCapStarted()
        #expect(feedback.recentEntries.first?.choice == .accepted)
    }

    @Test func savingACheckInElsewhereKeepsTheRotationOfferInTheSlot() async throws {
        let (store, _) = history()
        // With the run's effort already skipped, the check-in is next in line behind the rotation offer.
        let run = RunActivity(
            id: "recent", source: .garmin, name: "Park run", startedAt: now.addingTimeInterval(-20 * 3_600),
            durationSeconds: 1_800, distanceMeters: 4_000
        )
        var profile = try await store.profile()
        profile.record(RunEffortReport(run, skipped: true))
        try await store.save(profile)
        let answered = CheckInStore([CheckIn(day: today, legResponse: .normal)])
        let model = await load(store, hoursSinceStart: 20, checkIns: answered)
        #expect(model.pendingPrompt == .rotationOffer)

        await model.reloadAfterCheckInSaved(now: now)

        #expect(model.pendingPrompt == .rotationOffer)
    }

    @Test func limitedMovementLeavesTheSessionPending() async {
        let (store, _) = history()
        let answers = CheckInStore([CheckIn(day: today, legResponse: .limited)])
        let model = await load(store, hard: false, checkIns: answers)

        #expect(model.nextAction == .rest)
        #expect(model.rotationOffer == nil)
        #expect(await model.acceptRotation() == nil)
        #expect(model.nextAction == .rest)
        #expect(model.rotationExplanation.isEmpty)
    }

    @Test func torsoAndWarningSignsDoNotAskAboutWarmup() async {
        let (torsoStore, routines) = history(torsoFirst: true)
        let torso = await load(torsoStore, checkIns: CheckInStore())
        #expect(!torso.shouldAskLegResponse)
        #expect(torso.nextAction == .startStrength(routines[0]))

        let (legStore, _) = history()
        let warning = CheckIn(day: today, exerciseWarningSigns: true, legResponse: .heavy)
        let legs = await load(legStore, checkIns: CheckInStore([warning]))
        #expect(!legs.shouldAskLegResponse)
        #expect(legs.nextAction == .rest)
        #expect(legs.rotationOffer == nil)
    }

    @Test(arguments: [CheckIn.LegResponse.skipped, .notWarmedUp])
    func unansweredWarmupKeepsTheUnderlyingDecision(response: CheckIn.LegResponse) async {
        let (store, routines) = history()
        let model = await load(store, hard: false, checkIns: CheckInStore([CheckIn(day: today, legResponse: response)]))
        #expect(!model.shouldAskLegResponse)
        #expect(model.nextAction == .startStrength(routines[0]))
        #expect(model.rotationRPECap(for: routines[0]) == nil)
    }

    @Test func aLightRunKeepsThePlanAndExplainsItOnlyInWhy() async {
        let (store, routines) = history()
        let model = await load(store, hard: false)
        #expect(model.nextAction == .startStrength(routines[0]))
        #expect(model.rotationOffer == nil)
        #expect(model.rotationExplanation.first == "Keep A as planned.")
        #expect(model.rotationExplanation.contains { $0.contains("Park run") && $0.contains("29.5 hours ago") })
        #expect(model.rotationExplanation.contains("Elevation: 25 m descent"))
        #expect(model.rotationExplanation.contains { $0.hasPrefix("Previous leg session: B") })
        #expect(model.rotationExplanation.contains("Readiness: Green · coaching heuristic"))
    }

    @Test func aCloseRunWithUnknownExposureDoesNotMoveTheLegSession() async {
        let (store, routines) = history()
        let model = await load(store, hard: false, hoursSinceStart: 20, hasEarlierRun: false)
        #expect(model.nextAction == .startStrength(routines[0]))
        #expect(model.rotationOffer == nil)
        #expect(model.rotationExplanation.contains("Recent running exposure is unknown."))
        #expect(model.rotationExplanation.contains { $0.contains("19.5 hours ago") })
    }

    enum Effort: CaseIterable {
        case easy, hard, unknown
    }

    @Test(arguments: Effort.allCases)
    func theSameRunIsAssessedAgainstTheActualLegDemand(effort: Effort) async {
        let (legs, routines) = history()
        let (torso, torsoRoutines) = history(torsoFirst: true)
        let (torsoWithLegs, hybridRoutines) = history(torsoWithLegs: true)
        let hard = effort == .hard
        let known = effort != .unknown
        let legsModel = await load(legs, hard: hard, hoursSinceStart: 20, hasEarlierRun: known, effortKnown: known)
        let torsoModel = await load(torso, hard: hard, hoursSinceStart: 20, hasEarlierRun: known, effortKnown: known)
        let hybridModel = await load(
            torsoWithLegs, hard: hard, hoursSinceStart: 20, hasEarlierRun: known, effortKnown: known
        )

        #expect(torsoModel.nextAction == .startStrength(torsoRoutines[0]))
        #expect(torsoModel.rotationOffer == nil)
        #expect(torsoModel.rotationExplanation.isEmpty)

        #expect(legsModel.nextAction == .startStrength(routines[0]))
        #expect(hybridModel.nextAction == .startStrength(hybridRoutines[0]))
        #expect(legsModel.rotationOffer?.kind == (hard ? .swap : nil))
        #expect(hybridModel.rotationOffer?.kind == legsModel.rotationOffer?.kind)
        for model in [legsModel, hybridModel] {
            #expect(model.rotationExplanation.contains { $0.contains("Park run") && $0.contains("19.5 hours ago") })
            #expect(model.rotationExplanation.contains("Readiness: Green · coaching heuristic"))
            if known {
                let effect = hard ? "Aerobic training effect 4.2" : "Aerobic training effect 2"
                #expect(model.rotationExplanation.contains { $0.contains(effect) })
            } else {
                #expect(model.rotationExplanation.contains("Recent running exposure is unknown."))
                #expect(model.rotationExplanation.contains { $0.contains("Unknown · 19.5 hours ago") })
            }
        }
        #expect(legsModel.rotationExplanation.first == (hard ? legsModel.rotationOffer?.title : "Keep A as planned."))
    }

    @Test func datedAndExplicitStrengthIntentAssessTheSameRunWithoutReordering() async throws {
        let (store, routines) = history(variableRest: true)
        let intent = await load(store, hoursSinceStart: 20)
        #expect(intent.rotationExplanation.isEmpty)
        intent.setShowsOptionalStrength(true)
        let advice = intent.optionalStrengthRunAdvice
        #expect(advice.first == "Keep A at the previous load and cap the targets at RPE 8.")
        #expect(intent.rotationOffer == nil)
        #expect(intent.scheduledStrengthToday == nil)

        var goal = TrainingGoal(kind: .hybrid)
        let assignment = PlannedStrength(day: today, routineID: routines[0].id)
        goal.setStrengthSchedule([assignment])
        let profile = AthleteProfile(goal: goal)
        try await store.save(profile)
        let dated = await load(store, hoursSinceStart: 20)
        #expect(dated.scheduledStrengthToday?.id == assignment.id)
        #expect(dated.pendingRotationSummary == nil)
        #expect(dated.nextAction == .startStrength(routines[0]))
        #expect(dated.rotationExplanation == advice)
        #expect(dated.rotationOffer == nil)
        #expect(!dated.canRequestStrengthOption)
        #expect(try await store.profile() == profile)
    }

    @Test func aStableProjectionStartsOnlyOnItsProjectedDayAndYieldsToAnAssignment() async throws {
        let (store, routines) = history()
        let yesterday = now.addingTimeInterval(-86_400)
        let beforeProjectedDay = await load(store, at: yesterday, hoursSinceStart: 44)
        #expect(beforeProjectedDay.nextAction != .startStrength(routines[0]))
        #expect(beforeProjectedDay.pendingRotationSummary == "Next in your rotation: A")
        #expect(beforeProjectedDay.rotationOffer == nil)

        let projectedDay = await load(store, hoursSinceStart: 20)
        #expect(projectedDay.nextAction == .startStrength(routines[0]))
        #expect(projectedDay.pendingRotationSummary == nil)
        #expect(projectedDay.rotationOffer?.kind == .swap)

        var goal = TrainingGoal(kind: .hybrid)
        let assignment = PlannedStrength(day: today, routineID: routines[3].id)
        goal.setStrengthSchedule([assignment])
        let profile = AthleteProfile(goal: goal)
        try await store.save(profile)
        let assigned = await load(store, hoursSinceStart: 20)
        #expect(assigned.nextAction == .startStrength(routines[3]))
        #expect(assigned.scheduledStrengthToday?.id == assignment.id)
        #expect(assigned.pendingRotationSummary == nil)
        #expect(assigned.rotationOffer == nil)
        #expect(try await store.profile() == profile)
    }

    @Test func aPriorityRunWinsOverAProjectedLiftWithoutReordering() async throws {
        let (store, _) = history()
        let interval = PlannedRun(day: today, purpose: .intervals, durationMinutes: 40)
        let profile = AthleteProfile(goal: TrainingGoal(kind: .hybrid, nextRun: interval, priority: .running))
        try await store.save(profile)

        let model = await load(store, hoursSinceStart: 20)
        #expect(model.nextAction == .reviewRun)
        #expect(model.scheduledRunsToday.map(\.id) == [interval.id])
        #expect(model.rotationOffer == nil)
        #expect(model.rotationExplanation.isEmpty)
        #expect(try await store.profile() == profile)
    }

    @Test func acceptingASwapStartsTheLighterRoutineAndRecordsItsOriginalDay() async throws {
        let (store, routines) = history()
        let feedback = RotationFeedback()
        feedback.setEnabled(true)
        let model = await load(store, feedback: feedback)
        #expect(feedback.recentEntries.isEmpty)
        model.recordRotationFeedbackShown(.swap)
        #expect(model.rotationOffer?.title.contains("do C today, A on") == true)
        #expect(model.rotationOffer?.orderPreview == "Strength order: C → B → A → D")
        #expect(model.nextAction == .startStrength(routines[0]))
        let started = await model.acceptRotation()
        #expect(started == routines[2])
        #expect(feedback.recentEntries.first?.choice == .accepted)
        let saved = try #require(await store.profile().rotationAdjustments.first)
        #expect(saved.day == today)
        #expect(saved.kind == .swap(from: routines[0].id.uuidString, to: routines[2].id.uuidString))
        #expect(saved.swapDay == today.adding(days: 4, calendar: calendar))
        let relaunched = await load(store)
        #expect(relaunched.rotationOffer == nil)
        #expect(relaunched.nextAction == .startStrength(routines[2]))
    }

    @Test func aSwapFromHistoryCanStartWithoutChangingTheSlotIdentity() async throws {
        let (store, _) = history(templates: false)
        var profile = AthleteProfile()
        profile.deloadPostponedUntil = today.adding(days: 7, calendar: calendar)
        try await store.save(profile)
        let model = await load(store)
        let accepted = await model.acceptRotation()
        let routine = try #require(accepted)
        #expect(routine.name == "C")
        #expect(model.startsFromRotationHistory(routine))

        let date = now
        let workout = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { date })
        await workout.start(routine, startsFromRotationHistory: model.startsFromRotationHistory(routine))
        let draft = try #require(workout.exercises.first)
        let set = try #require(draft.workingSets.first)
        workout.setDone(true, set: set.id, in: draft.id)
        #expect(await workout.finish())
        let saved = await store.sessions(from: now, to: now)
        #expect(saved.first?.name == "C")
        #expect(saved.first?.routineID == nil)

        let interveningDay = now.addingTimeInterval(2 * 86_400)
        let next = await load(store, at: interveningDay)
        guard case let .startStrength(intervening) = next.nextAction else {
            Issue.record("The rotation should still recognize the intervening session")
            return
        }
        #expect(intervening.name == "B")
        let interveningWorkout = WorkoutModel(
            workouts: store, exercises: store, progression: store, clock: { interveningDay }
        )
        await interveningWorkout.start(intervening, startsFromRotationHistory: true)
        let legs = try #require(interveningWorkout.exercises.first)
        let working = try #require(legs.workingSets.first)
        interveningWorkout.setDone(true, set: working.id, in: legs.id)
        #expect(await interveningWorkout.finish())
        let destination = await load(store, at: now.addingTimeInterval(4 * 86_400))
        guard case let .startStrength(heavy) = destination.nextAction else {
            Issue.record("The rotation should recognize the moved session")
            return
        }
        #expect(heavy.name == "A")
    }

    @Test func acceptingAPostponementMovesTheLiftAndCapsItIfTheRunStillMatters() async throws {
        let (store, routines) = history(allHeavy: true)
        let model = await load(store)
        #expect(model.rotationOffer?.acceptTitle == "Postpone session")
        #expect(model.rotationOffer?.orderPreview == "Strength order: A → B → C → D")
        let started = await model.acceptRotation()
        #expect(started == nil)
        #expect(model.nextAction == .rest)
        #expect(await store.profile().rotationAdjustments.map(\.kind) == [.postpone(days: 1)])

        // The same run is still within the carry-over window early on the shifted day.
        let shifted = now.addingTimeInterval(86_400 - 10 * 3_600)
        let nextDay = await load(store, at: shifted)
        #expect(nextDay.nextAction == .startStrength(routines[0]))
        #expect(nextDay.rotationOffer == nil)
        let cap = try #require(nextDay.rotationCap(for: routines[0]))
        #expect(cap.maximumRPE == 8)
        #expect(cap.carryover == .notable)

        let workout = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { shifted })
        await workout.start(routines[0], rotationCap: cap)
        let draft = try #require(workout.exercises.first)
        #expect(draft.target.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 && $0.targetRPE <= 8 })
        let set = try #require(draft.workingSets.first)
        workout.setDone(true, set: set.id, in: draft.id)
        #expect(await workout.finish())
        let sessions = await store.sessions(from: shifted, to: shifted)
        #expect(sessions.first?.entries.first?.countsForProgression == false)
        #expect(sessions.first?.rotationCap == cap)
    }

    @Test func priorityRunTomorrowDoesNotChangeUncappedStrengthRows() async throws {
        let (store, routines) = history(templates: true)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setStrengthSchedule([PlannedStrength(day: today, routineID: routines[0].id)])
        try await store.save(AthleteProfile(goal: goal))
        let normal = await load(store)
        let tomorrow = today.adding(days: 1, calendar: calendar)
        goal.nextRun = PlannedRun(day: tomorrow, purpose: .intervals)
        try await store.save(AthleteProfile(goal: goal))
        let planned = await load(store)
        let normalRows = try #require(normal.strengthOption).exerciseRows
        let plannedRows = try #require(planned.strengthOption).exerciseRows
        #expect(!normalRows.isEmpty)
        #expect(normalRows == plannedRows)
    }

    @Test(arguments: [PlannedRun.Purpose.intervals, .long, .race, .rest])
    func postponementDoesNotMoveLegWorkOntoAProtectedRunDay(purpose: PlannedRun.Purpose) async throws {
        let (store, routines) = history(allHeavy: true)
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let goal = TrainingGoal(kind: .hybrid, nextRun: PlannedRun(day: tomorrow, purpose: purpose))
        try await store.save(AthleteProfile(goal: goal))
        let model = await load(store)

        #expect(model.rotationOffer == nil)
        #expect(model.nextAction == .startStrength(routines[0]))
        #expect(model.rotationRPECap(for: routines[0]) == 8)
        #expect(await model.acceptRotation() == nil)
        #expect(await store.profile().rotationAdjustments.isEmpty)
    }

    @Test func keepPlanSurvivesRelaunchAndLeavesTheOriginalRoutine() async {
        let (store, routines) = history()
        var dismissed: CalendarDay?
        let model = await load(store, saveDismissal: { dismissed = $0 })
        #expect(model.rotationOffer?.dismissTitle == "Keep plan")
        #expect(model.rotationExplanation.contains { $0.contains("Aerobic training effect 4.2") })
        model.dismissRotation()
        #expect(model.rotationOffer == nil)
        #expect(model.rotationExplanation.isEmpty)
        #expect(model.nextAction == .startStrength(routines[0]))
        #expect(dismissed == today)
        let relaunched = await load(store, dismissed: dismissed)
        #expect(relaunched.rotationOffer == nil)
        #expect(relaunched.nextAction == .startStrength(routines[0]))
        #expect(await store.profile().rotationAdjustments.isEmpty)
        let stale = await load(store, dismissed: today.adding(days: -1, calendar: calendar))
        #expect(stale.rotationOffer != nil)
    }

    @Test func reportedPainTakesPriorityOverNormalRotationAdviceAndWorkoutResume() async throws {
        let (store, _) = history()
        let mild = LocalizedPain(zone: .knee, extent: .focal, quality: .sharp, severityDuringActivity: 2)
        let limited = LocalizedPain(zone: .knee, extent: .diffuse, quality: .dullAche, severityDuringActivity: 1,
                                    limitsMovement: true)
        let rebounded = LocalizedPain(zone: .knee, extent: .focal, quality: .dullAche,
                                      settledOvernight: true, worseThanYesterday: true)
        for pain in [mild, limited, rebounded] {
            let answers = CheckInStore([CheckIn(day: today, localizedPain: pain)])
            let model = await load(store, hoursSinceStart: 20, checkIns: answers)
            let card = try #require(model.painGuidance)
            #expect(model.readinessLevel == .green)
            #expect(model.nextAction == .rest)
            #expect(model.nextAction(continuing: .resume("A")) == .rest)
            #expect(model.heroTitle == card.title)
            #expect(model.symptomAdviceNotice == HealthAdviceText.disclaimer)
            #expect(!model.shouldAskLegResponse)
            #expect(model.rotationOffer == nil)
            #expect(model.rotationExplanation.isEmpty)
            #expect(model.strengthOption == nil)
            #expect(model.optionalStrengthRunAdvice.isEmpty)
            #expect(model.runningOption == nil)
        }
    }

    @Test func symptomPriorityKeepsDatedAssignmentsWithoutOfferingAWorkout() async throws {
        let (store, routines) = history()
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([PlannedStrength(day: today, routineID: routines[0].id)])
        goal.setRunningSchedule([PlannedRun(day: today, purpose: .easy, durationMinutes: 30)])
        try await store.save(AthleteProfile(goal: goal))
        let soreness = LocalizedPain(zone: .thigh, extent: .diffuse, quality: .dullAche)
        let checkIns = CheckInStore([CheckIn(day: today, exerciseWarningSigns: true, localizedPain: soreness)])
        let model = await load(store, hoursSinceStart: 20, checkIns: checkIns)

        #expect(model.scheduledStrengthToday != nil)
        #expect(model.scheduledRunsToday.count == 1)
        #expect(model.nextAction == .rest)
        #expect(model.rotationExplanation.isEmpty)
        #expect(model.runningOption == nil)
        #expect(model.strengthOption == nil)
        #expect(model.visiblePainGuidance == nil)
        #expect(model.painGuidance?.emphasis == .calm)
    }

    @Test func illnessAndWarningSignsTakePriorityOverALighterLift() async throws {
        let (store, routines) = history()
        let illness = CheckIn(day: today, isSick: true, legResponse: .heavy)
        let warning = CheckIn(day: today, isSick: true, exerciseWarningSigns: true, legResponse: .heavy)
        for report in [illness, warning] {
            let model = await load(store, hard: false, checkIns: CheckInStore([report]))
            #expect(model.nextAction == .rest)
            #expect(!model.shouldAskLegResponse)
            #expect(model.rotationRPECap(for: routines[0]) == nil)
            #expect(model.heroRotationFeedbackKind == nil)
            #expect(model.symptomAdviceNotice == HealthAdviceText.disclaimer)
            if report.exerciseWarningSigns == true {
                #expect(model.symptomUrgencyDetail?.contains("seek emergency help now") == true)
                await model.logRest(now: now)
                #expect(model.nextAction == .restLogged)
                #expect(model.heroReason == model.symptomUrgencyDetail)
            }
        }
    }

    @Test func failedAcceptanceLeavesTheOfferAvailableToRetry() async {
        let (store, routines) = history()
        let model = await load(store)
        await store.setFailing(true)
        let started = await model.acceptRotation()
        #expect(started == nil)
        #expect(model.rotationOffer != nil)
        #expect(model.rotationSaveError != nil)
        #expect(model.nextAction == .startStrength(routines[0]))
    }
}

private struct RotationRunSource: MetricsSource {
    let kind = DataSourceKind.garmin
    let day: CalendarDay
    let runs: [RunActivity]

    func isAvailable() async -> Bool { true }

    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        var metrics = DailyMetrics(day: day, sources: [kind])
        metrics.sleepSeconds = 8 * 3_600
        return [metrics]
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { runs }
}
