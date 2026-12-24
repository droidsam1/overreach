import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

extension TodayModel {
    struct LiftRunContext {
        let run: RunActivity
        let carryover: RunCarryover.Assessment
        let previousLegs: RotationProjection.Session?
        let now: Date
    }

    /// The adjustment shares the secondary action slot under the hero.
    public var rotationOffer: TodayRotationOffer? {
        guard let loadedDay, dismissedRotationDay != loadedDay, rotationCanBeShown else { return nil }
        return rotationDecision?.offer
    }

    public var rotationExplanation: [String] {
        if strengthInputs?.assignedRoutine != nil { return strengthRunAdvice }
        guard dismissedRotationDay != loadedDay, rotationCanBeShown else { return [] }
        return rotationDecision?.explanation ?? []
    }

    var rotationCanBeShown: Bool {
        guard !isLoading, symptomAdvice == nil else { return false }
        if case .startStrength = nextAction { return true }
        return false
    }

    public var heroRotationFeedbackKind: RotationFeedback.Kind? {
        switch nextAction {
        case .checkIn where shouldAskLegResponse:
            return .warmUpQuestion
        case let .startStrength(routine) where checkIn?.legResponse == .heavy && rotationCap(for: routine) != nil:
            return .cap
        default:
            return nil
        }
    }

    public func recordRotationFeedbackShown(_ kind: RotationFeedback.Kind) {
        guard let loadedDay, rotationOffer?.kind == kind || heroRotationFeedbackKind == kind else { return }
        rotationFeedback.shown(kind, on: loadedDay)
    }

    public func recordWarmUpQuestionSaved(_ sheet: CheckInModel) {
        guard sheet.legResponseQuestionTitle != nil, let response = sheet.legResponse else { return }
        let choice: RotationFeedback.Choice = switch response {
        case .normal, .heavy, .limited: .answered
        case .notWarmedUp, .skipped: .skipped
        }
        rotationFeedback.chose(choice, for: .warmUpQuestion, on: sheet.day)
    }

    public func recordRotationCapStarted() {
        guard let loadedDay, heroRotationFeedbackKind == .cap else { return }
        rotationFeedback.chose(.accepted, for: .cap, on: loadedDay)
    }

    public func rotationFeedbackDate(_ day: CalendarDay) -> String {
        day.startDate(in: calendar).formatted(.dateTime.locale(format.locale).year().month().day())
    }

    public func dismissRotation() {
        guard let offer = rotationOffer, !isAcceptingRotation, let loadedDay else { return }
        rotationFeedback.chose(.keptPlan, for: offer.kind, on: loadedDay)
        dismissedRotationDay = loadedDay
        rotationSaveError = nil
        saveDismissedRotationDay(loadedDay)
        dismissPendingPrompt()
    }

    /// Saves before starting the replacement. A postponement leaves today free.
    public func acceptRotation() async -> Routine? {
        guard let offer = rotationOffer, !isAcceptingRotation, let decision = rotationDecision,
              var adjustment = decision.suggestion.adjustment, let profiles else { return nil }
        isAcceptingRotation = true
        rotationSaveError = nil
        defer { isAcceptingRotation = false }
        let routine = rotationSwapRoutine
        adjustment.swapDay = decision.partner?.day
        adjustment.carryover = decision.carryover.level
        if case .postpone = adjustment.kind {
            adjustment.postponedSlotID = decision.next.slot.id
        }
        do {
            var profile = try await profiles.profile()
            profile.record(adjustment)
            try await profiles.save(profile)
        } catch {
            rotationSaveError = L10n.text("Could not save the rotation change. Try again.")
            return nil
        }
        rotationFeedback.chose(.accepted, for: offer.kind, on: decision.suggestion.day)
        await load(now: decision.now)
        return routine
    }

    public func rotationRPECap(for routine: Routine) -> Double? {
        rotationCap(for: routine)?.maximumRPE
    }

    public func rotationCap(for routine: Routine) -> RotationAdjustment.Outcome? {
        guard rotationCanBeShown, heroTrainingAction == .startStrength(routine), let rotationDecision,
              case let .keepCapped(maxRPE) = rotationDecision.suggestion.action else { return nil }
        return .init(action: .capped, carryover: rotationDecision.carryover.level,
                     reason: rotationDecision.suggestion.reasons.first, maximumRPE: maxRPE)
    }

    public func startsFromRotationHistory(_ routine: Routine) -> Bool {
        nameBasedRotationRoutine == routine.id
    }

    func currentRotationStrength(_ context: RotationStrengthContext) -> (RotationStrength, Bool) {
        let usesRotation = !strengthTargetMet && !context.blockStrengthUnavailable && recentWorkouts?.planned == nil
            && context.assignment == nil && !context.strengthDone
        guard usesRotation else { return (RotationStrength(), false) }
        return (
            rotationStrength(context.rotation, today: context.today, record: context.record,
                             adjustments: context.adjustments), true
        )
    }

    struct RotationStrength {
        var routine: Routine?
        var swapped = false
        var postponed = false
    }

    func pendingRotation(after resolved: RotationStrength) -> String? {
        guard resolved.routine == nil, !resolved.postponed, let pending = recentWorkouts?.rotation?.next else {
            return nil
        }
        return L10n.format("Next in your rotation: {1}", pending.name)
    }

    private func rotationStrength(
        _ projection: RotationProjection?, today: CalendarDay, record: TrainingRecord,
        adjustments: [RotationAdjustment]
    ) -> RotationStrength {
        guard let projection else { return RotationStrength() }
        let originalDay = projection.last.day.adding(days: projection.cadenceDays, calendar: calendar)
        if originalDay == today, projection.upcoming.first?.day != today { return RotationStrength(postponed: true) }
        guard let projected = projection.session(on: today) else { return RotationStrength() }
        let target = adjustments.last { adjustment in
            guard adjustment.day == today, case let .swap(from, _) = adjustment.kind else { return false }
            return from == projected.slot.id
        }
        let slotID: String
        if case let .swap(_, swapped)? = target?.kind { slotID = swapped } else { slotID = projected.slot.id }
        let routine = Self.rotationRoutine(slotID, record: record)
        if slotID.hasPrefix("name:") { nameBasedRotationRoutine = routine?.id }
        return RotationStrength(routine: routine, swapped: target != nil)
    }

    private static func rotationRoutine(_ slotID: String, record: TrainingRecord) -> Routine? {
        if let routine = record.routines.first(where: { $0.id.uuidString == slotID }) { return routine }
        guard let session = record.sessions.last(where: { SessionRotation.slot(for: $0).id == slotID })
        else { return nil }
        return Routine(id: session.routineID ?? session.id, name: session.name, focus: session.focus,
                       exerciseIDs: session.entries.map(\.exerciseID))
    }

    func liftRun(
        _ runs: [RunActivity], record: TrainingRecord, profile: AthleteProfile?, since: Date? = nil, now: Date
    ) -> LiftRunContext? {
        let earliest = since ?? record.sessions.filter { $0.isCompleted(through: now) }.map(\.startedAt).max()
        guard let run = runs.filter({ activity in
            let end = activity.startedAt.addingTimeInterval(activity.durationSeconds)
            return activity.durationSeconds.isFinite && activity.durationSeconds > 0 && end <= now
                && end.timeIntervalSince(now) >= -RunCarryover.recentWindow
                && (earliest.map { activity.startedAt >= $0 } ?? true)
        }).max(by: { $0.startedAt < $1.startedAt }) else { return nil }
        let previous = RotationProjection.previousLegSession(
            before: run.startedAt, sessions: record.sessions, exercises: record.exercises, calendar: calendar
        )
        let goal = profile?.goal.flatMap { $0.kind == .hybrid ? $0 : nil }
        let tag = goal?.scheduledRuns.first { $0.completion?.matches(run) == true }?.purpose
        let carryover = RunCarryover.assessment(
            run: run, recentRuns: runs, checkIn: checkIn, nextSessionStart: now,
            painReport: painReports(of: goal).last { $0.matches(run) }, tag: tag
        )
        return LiftRunContext(run: run, carryover: carryover, previousLegs: previous, now: now)
    }

    func loadRotationDecision(
        _ rotation: RotationProjection, runs: [RunActivity], record: TrainingRecord,
        profile: AthleteProfile?, now: Date
    ) {
        let today = CalendarDay(now, calendar: calendar)
        guard case .startStrength = heroTrainingAction,
              let next = rotation.upcoming.first, next.day == today, next.demand != .none,
              let context = liftRun(
                  runs, record: record, profile: profile, since: rotation.last.day.startDate(in: calendar), now: now
              ) else { return }
        legResponseRelevant = context.carryover.level != .unknown
        let legResponse = checkIn?.legResponse
        let run = context.run
        let previous = context.previousLegs
        let carryover = context.carryover
        let unavailableDays = postponementUnavailableDays(profile: profile)
        guard let suggestion = RotationAdjustment.suggest(
            projection: rotation, carryover: carryover.level, readiness: readiness.level,
            previousLegSession: previous, runDay: CalendarDay(run.startedAt, calendar: calendar),
            recorded: profile?.rotationAdjustments ?? [], legResponse: legResponse,
            postponementUnavailableDays: unavailableDays, calendar: calendar
        ) else { return }

        var partner: RotationProjection.Session?
        if case let .swap(_, lighter) = suggestion.action {
            partner = rotation.upcoming.dropFirst().first { $0.slot.id == lighter.id }
            rotationSwapRoutine = Self.rotationRoutine(lighter.id, record: record)
            guard rotationSwapRoutine != nil, profiles != nil else { return }
        }
        if case .postpone = suggestion.action, profiles == nil { return }
        rotationDecision = TodayRotationDecision(
            suggestion: suggestion, carryover: carryover, next: next, partner: partner, upcoming: rotation.upcoming,
            run: run, legResponse: legResponse,
            previousLegs: previous, readiness: readiness.level, now: now, calendar: calendar, format: format
        )
    }

    private func postponementUnavailableDays(profile: AthleteProfile?) -> Set<CalendarDay> {
        guard let profile else { return [] }
        let protectedRuns = (profile.goal?.scheduledRuns ?? []).filter {
            !$0.isPostponed && $0.purpose != .easy
        }
        return Set(profile.restDays)
            .union(profile.goal?.scheduledStrength.map(\.day) ?? [])
            .union(protectedRuns.map(\.day))
    }
}
