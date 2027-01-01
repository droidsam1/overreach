import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

extension TodayModel {
    /// The running block's optional routines (skill, mobility) as extras to start, shown inside the plan card
    /// (no block of their own: the budget is full). Empty when today calls for rest:
    /// a symptom precaution, a red light or rest logged.
    public var optionalRoutineExtras: [OptionalRoutineExtra] {
        guard !isLoading, !restLoggedToday, symptomAdvice == nil, readiness.level != .red,
              nextAction != .rest, nextAction != .restLogged else { return [] }
        return optionalExtraCandidates
    }

    func loadStrengthOption(
        today: CalendarDay, now: Date, assignedRoutine: Routine?,
        snapshot: TrainingRecordLoader.Snapshot
    ) {
        let record = snapshot.record
        let historyStart = now.addingTimeInterval(-ProgressionTargets.historyWindow)
        let familiarityStart = today.adding(days: -EasyStrengthAdjustment.familiarityDays, calendar: calendar)
            .startDate(in: calendar)
        strengthInputs = StrengthInputs(
            assignedRoutine: assignedRoutine,
            plannedRoutine: snapshot.settingsFailed ? nil : pendingBlockStrength?.routine,
            sessions: record.sessions,
            catalog: assignedRoutine != nil && snapshot.settingsFailed ? [] : record.exercises,
            settings: record.settings, historyStart: historyStart, familiarityStart: familiarityStart
        )
        rebuildStrengthOption()
    }

    // MARK: Next strength session

    /// Only a dated strength session gets a comparison without asking.
    public var canRequestStrengthOption: Bool {
        strengthInputs != nil && strengthInputs?.assignedRoutine == nil && !restLoggedToday
    }

    public var showsOptionalStrength: Bool {
        canRequestStrengthOption && optionalStrengthDay != nil && optionalStrengthDay == loadedDay
    }

    public func setShowsOptionalStrength(_ show: Bool) {
        guard canRequestStrengthOption else { return }
        optionalStrengthDay = show ? loadedDay : nil
        rebuildStrengthOption()
    }

    /// Says which workout the athlete will do next, when the app could not tell or guessed wrong. It lasts for today.
    public func chooseStrengthSession(_ id: String) {
        guard let day = loadedDay, strengthChoices.contains(where: { $0.id == id }) else { return }
        chosenWorkout = (day, id)
        updateStrengthChoices()
        rebuildStrengthOption()
        updateDeloadSession()
    }

    /// Completed sessions in this window are enough to see a rotation of up to six workouts done once or twice a week.
    struct WorkoutContext {
        let sessions: [StrengthSession]
        let catalog: [Exercise]
        let settings: [UUID: ProgressionSettings]
        let rotation: SessionRotation?
        /// The routine a declared plan or today's assignment has next. It wins over a detected rotation.
        let planned: SessionRotation.Slot?
        let recent: [SessionRotation.Slot]
        let routine: Routine?
        let prescriptionSessions: [StrengthSession]
        let adjustment: TrainingBlock.WeekAdjustment?
        let effortScale: EffortScale
    }

    struct StrengthInputs {
        let assignedRoutine: Routine?
        let plannedRoutine: Routine?
        let sessions: [StrengthSession]
        let catalog: [Exercise]
        let settings: [UUID: ProgressionSettings]
        let historyStart: Date
        let familiarityStart: Date
    }

    struct RotationStrengthContext {
        let rotation: RotationProjection?
        let today: CalendarDay
        let record: TrainingRecord
        let adjustments: [RotationAdjustment]
        let assignment: PlannedStrength?
        let blockStrengthUnavailable: Bool
        let strengthDone: Bool
    }

    /// The workout that comes next: the athlete's choice for today, the plan's next routine, or the rotation's next.
    var nextWorkout: StrengthOption.Basis? {
        guard let context = recentWorkouts, context.planned == nil else { return nil }
        if let chosen = chosenWorkout, let slot = strengthChoices.first(where: { $0.id == chosen.id }) {
            return .chosen(SessionRotation.Slot(id: slot.id, name: slot.title))
        }
        return context.rotation.map { .rotation($0.next) }
    }

    func updateStrengthChoices() {
        guard !strengthTargetMet, symptomAdvice == nil, let context = recentWorkouts, context.planned == nil else {
            strengthChoices = []
            strengthChoiceNote = nil
            return
        }
        let slots = context.rotation?.order ?? context.recent
        strengthChoices = slots.count >= 2 ? slots.map { StrengthChoice(id: $0.id, title: $0.name) } : []
        let selected = chosenWorkout?.id ?? context.rotation?.next.id
        strengthChoices = strengthChoices.map {
            StrengthChoice(id: $0.id, title: $0.title, isSelected: $0.id == selected)
        }
        if let rotation = context.rotation, rotation.order.count >= 2 {
            let cycle = rotation.order.map(\.name).joined(separator: " → ")
            strengthChoiceNote = L10n.format("You rotate through {1}. Next up: {2}.", cycle, rotation.next.name)
        } else if strengthChoices.count >= 2 {
            strengthChoiceNote = L10n.text(
                "Your recent sessions don't follow a fixed order yet. Choose the one you plan to do."
            )
        } else {
            strengthChoiceNote = nil
        }
    }

    public var showsScheduledStrengthExample: Bool {
        scheduledStrengthToday != nil && strengthOption != nil && readiness.level == .amber
    }

    public var optionalStrengthRunAdvice: [String] {
        showsOptionalStrength ? strengthRunAdvice : []
    }

    var strengthRunAdvice: [String] {
        guard !isLoading, !restLoggedToday, symptomAdvice == nil,
              strengthInputs?.assignedRoutine != nil || showsOptionalStrength,
              let context = liftRunContext, let next = liftRunSession(at: context.now) else { return [] }
        guard let suggestion = RotationAdjustment.suggest(
            projection: nil, session: next, carryover: context.carryover.level, readiness: readiness.level,
            previousLegSession: context.previousLegs, runDay: CalendarDay(context.run.startedAt, calendar: calendar),
            legResponse: checkIn?.legResponse, calendar: calendar
        ) else { return [] }
        return TodayRotationDecision(
            suggestion: suggestion, carryover: context.carryover, next: next, partner: nil, upcoming: [],
            run: context.run, legResponse: checkIn?.legResponse, previousLegs: context.previousLegs,
            readiness: readiness.level, now: context.now, calendar: calendar, format: format
        ).explanation
    }

    func liftRunSession(at now: Date) -> RotationProjection.Session? {
        guard let day = loadedDay, let inputs = strengthInputs else { return nil }
        let routine = inputs.assignedRoutine ?? inputs.plannedRoutine
        let slot = routine.map { SessionRotation.Slot(id: $0.id.uuidString, name: $0.name) } ?? nextWorkout?.slot
        guard let slot, let last = inputs.sessions.filter({
            SessionRotation.slot(for: $0).id == slot.id && $0.isCompleted(through: now)
        }).max(by: { $0.startedAt < $1.startedAt }) else { return nil }
        return RotationProjection.Session(
            day: day, slot: slot, demand: RotationProjection.demand(of: last, exercises: inputs.catalog)
        )
    }

    private func rebuildStrengthOption() {
        guard let inputs = strengthInputs, inputs.assignedRoutine != nil || showsOptionalStrength else {
            strengthOption = nil
            return
        }
        let routine = inputs.assignedRoutine ?? inputs.plannedRoutine
        if let routine, let option = plannedVariantOption(routine, inputs: inputs) {
            strengthOption = option
            return
        }
        strengthOption = StrengthOption.make(
            routine: routine, isDated: inputs.assignedRoutine != nil, sessions: inputs.sessions,
            exercises: inputs.catalog, settings: inputs.settings, historyStart: inputs.historyStart,
            familiarityStart: inputs.familiarityStart, format: format, basis: routine == nil ? nextWorkout : nil,
            maintenance: questionProfile?.strengthMaintenance, day: loadedDay
        )
    }

    private func plannedVariantOption(_ routine: Routine, inputs: StrengthInputs) -> StrengthOption? {
        guard let context = recentWorkouts,
              let variant = AdaptedRoutineTargets.variant(
                in: context.adjustment, routineID: routine.id,
                allowVolumeTrial: deloadAdvice == nil && symptomAdvice == nil && readiness.level != .amber
                    && readiness.level != .red
              ),
              let preview = DeloadSessionPreview.make(.init(
                heading: routine.name, routine: routine, sessions: context.prescriptionSessions,
                exercises: inputs.catalog, settings: inputs.settings,
                context: .init(routine: routine, focus: routine.focus, dose: .variant(variant),
                               maximumRPE: rotationRPECap(for: routine), weightUnit: format.weightUnit),
                format: format, effortScale: context.effortScale,
                maintenance: questionProfile?.strengthMaintenance, day: loadedDay
              )) else { return nil }
        let evidence = variant.reason == .volumeExperiment
            ? L10n.text("Your choice") : ProgressionEvidence.deloadDesign.level.displayName
        return StrengthOption(
            heading: L10n.format("Up next in your plan · {1}", routine.name),
            exerciseRows: preview.rows.map {
                .init(id: $0.id, title: $0.title, reference: $0.reference, suggestion: $0.deload)
            },
            guidance: preview.reason ?? "",
            evidence: evidence
        )
    }
}

extension TodayModel {
    /// Offer a choice only for the light-effort cue. Existing rotation caps and safety advice take precedence.
    public func offersLightLiftChoice(for routine: Routine) -> Bool {
        guard !isLoading, symptomAdvice == nil, readiness.level == .amber,
              nextAction == .startStrength(routine), rotationRPECap(for: routine) == nil else { return false }
        return true
    }
}
