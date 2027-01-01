import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

extension TodayModel {
    func loadDeloadFollowUp(
        profile: AthleteProfile?, snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) {
        guard let profile, !snapshot.sessionsFailed, !snapshot.localReadFailed,
              case let .startStrength(routine) = heroTrainingAction else { return }
        let record = snapshot.record
        let familiar = record.sessions.contains {
            $0.isCompleted(through: now) && ($0.routineID == routine.id
                || SessionRotation.slot(for: $0).name == routine.name)
        }
        deloadFollowUp = DeloadFollowThroughAssessment.assess(
            profile: profile, training: record, familiarStrengthDue: familiar, now: now, calendar: calendar
        ).map { DeloadFollowUpCard($0, format: format, calendar: calendar) }
    }

    /// Accepts the proposed deload: a deload week from today. It also resets "weeks since the last deload".
    public func acceptDeload(now: Date = .now) async {
        let today = CalendarDay(now, calendar: calendar)
        let plan = deloadPlan
        let record = DeloadRecord(
            start: today, days: plan.durationDays, forLifeStress: plan == .stressAware ? true : nil,
            followUp: DeloadFollowUp(acceptedOn: today)
        )
        await saveDeload(record, now: now)
    }

    private func saveDeload(_ record: DeloadRecord, now: Date) async {
        guard let profiles else { return }
        let today = record.start
        do {
            try await profiles.updateProfile { profile in
                // A second tap on the same proposal must not record it twice.
                if !profile.deloads.contains(where: { $0.start == today }) { profile.deloads.append(record) }
                profile.deloadPostponedUntil = nil
            }
        } catch {
            choiceFailed { [weak self] in await self?.saveDeload(record, now: now) }
            return
        }
        choiceSaved()
        await load(now: now)
    }

    /// Persists an answer or skip before hiding the question. Save failure leaves it available for retry.
    @discardableResult
    public func answerDeloadFollowUp(
        _ card: DeloadFollowUpCard, answer: DeloadFollowUp.Answer, now: Date = .now
    ) async -> Bool {
        guard let profiles else { return false }
        let day = CalendarDay(now, calendar: calendar)
        do {
            try await profiles.updateProfile { profile in
                guard let index = profile.deloads.firstIndex(where: { $0.start == card.start }),
                      var followUp = profile.deloads[index].followUp else { throw CancellationError() }
                followUp.record(answer, on: day)
                profile.deloads[index].followUp = followUp
            }
        } catch { return false }
        await load(now: now)
        dismissPendingPrompt()
        return true
    }

    /// Hides the proposal for a week. It comes back then if training and recovery still suggest it.
    public func postponeDeload(now: Date = .now) async {
        guard let profiles else { return }
        let until = CalendarDay(now, calendar: calendar).adding(days: 6, calendar: calendar)
        do {
            try await profiles.updateProfile { $0.deloadPostponedUntil = until }
        } catch {
            choiceFailed { [weak self] in await self?.postponeDeload(now: now) }
            return
        }
        choiceSaved()
        deloadAdvice = nil
    }

    /// Answers whether a detected break counted as a deload, as Plan does (ADR-0029). A yes resets the deload
    /// interval; a no lets the proposal through.
    public func reviewBreak(accepted: Bool, now: Date = .now) async {
        guard case let .confirmBreak(period) = deloadAdvice?.state else { return }
        let decision = DeloadDecision(
            start: period.start, end: period.end, reason: period.reason, accepted: accepted,
            discipline: period.discipline
        )
        await saveBreakDecision(decision, now: now)
    }

    private func saveBreakDecision(_ decision: DeloadDecision, now: Date) async {
        guard let profiles else { return }
        do {
            try await profiles.updateProfile { $0.recordDeloadDecision(decision) }
        } catch {
            choiceFailed { [weak self] in await self?.saveBreakDecision(decision, now: now) }
            return
        }
        choiceSaved()
        await load(now: now)
    }

    /// The deload applied to the session that comes next. Without one, Today explains it in general terms.
    /// The plan the advice shows: the steadier week when the athlete reported stress.
    private var deloadPlan: DeloadPlan {
        switch deloadAdvice?.state {
        case let .proposed(explanation): explanation.lifeStress == .reported ? .stressAware : .standard
        case let .inProgress(_, forLifeStress): forLifeStress ? .stressAware : .standard
        default: .standard
        }
    }

    func updateDeloadSession() {
        deloadSession = nil
        guard !strengthTargetMet, symptomAdvice == nil, let advice = deloadAdvice,
              let context = recentWorkouts else { return }
        if case .confirmBreak = advice.state { return }
        let target: (slot: SessionRotation.Slot, heading: String)
        if let planned = context.planned {
            target = (planned, L10n.format("Next in your plan: {1}", planned.name))
        } else if let basis = nextWorkout {
            switch basis {
            case let .rotation(slot): target = (slot, L10n.format("Next in your rotation: {1}", slot.name))
            case let .chosen(slot): target = (slot, L10n.format("Your choice: {1}", slot.name))
            }
        } else {
            return
        }
        let last = context.sessions.filter { SessionRotation.slot(for: $0).id == target.slot.id }
            .max { $0.startedAt < $1.startedAt }
        guard let routine = context.routine ?? last.map(Routine.init(from:)) else { return }
        let variant = AdaptedRoutineTargets.variant(in: context.adjustment, routineID: routine.id,
                                                    allowVolumeTrial: false)
        let dose: RoutineSessionDose = variant.map { .variant($0) }
            ?? .reactiveDeload(stressAware: deloadPlan == .stressAware)
        deloadSession = DeloadSessionPreview.make(.init(
            heading: target.heading, routine: routine, sessions: context.prescriptionSessions,
            exercises: context.catalog, settings: context.settings,
            context: .init(routine: routine, focus: routine.focus, dose: dose,
                           maximumRPE: rotationRPECap(for: routine), weightUnit: format.weightUnit),
            format: format, effortScale: context.effortScale,
            maintenance: questionProfile?.strengthMaintenance, day: loadedDay
        ))
    }

    /// The deload card holds the next-session choice when it shows; the strength option has it otherwise.
    public var showsNextSessionInDeload: Bool { deloadHowTo != nil }

    /// How to apply the deload: to the next session shown below, or to any session when the app cannot tell which.
    public var deloadHowTo: String? {
        guard let advice = deloadAdvice else { return nil }
        if case .confirmBreak = advice.state { return nil }
        if let reason = deloadSession?.reason { return reason }
        if deloadSession != nil {
            return L10n.text("Apply it to every session of the week, starting with the next one:")
        }
        let step = ProgressionSettings.defaultIncrement(for: .barbell, weightUnit: format.weightUnit)
        let example = LoadPrescription.round(100, toIncrement: step)
        let deload = LoadPrescription.round(example * 0.9, toIncrement: step)
        return L10n.format(
            "Every session this week: for example, 4 × 6 at {1} becomes 2 × 6 at {2}, with at least 3 reps left.",
            format.weight(example), format.weight(deload)
        )
    }
}
