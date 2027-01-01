import Analytics
import Domain
import Foundation
import PresentationKit

extension DraftExercise {
    public var name: String { exercise.displayName }

    var restPrescription: RestPrescription {
        RestPrescription.resolve(focus: focus, profile: exercise.effectiveProgressionProfile,
                                 explicitRest: prescribedRestSeconds)
    }

    /// Focus declared for this exercise (remembered in its progression settings); `nil` = follow the session.
    public var declaredFocus: TrainingFocus? { appliedSettings?.focus }

    public var summary: TargetSummary { summary(format: Format()) }

    public var progressionOffer: ProgressionOffer? { progressionOffer(format: Format()) }

    func progressionOffer(format: Format) -> ProgressionOffer? {
        guard let choices = firstProgressionChoices, !choices.isEmpty, sets == setsBeforeProgressionChoice else {
            return nil
        }
        return ProgressionOffer.make(exercise: exercise, baseline: target, choices: choices,
                                     effortScale: effortScale, format: format)
    }

    public func summary(format: Format) -> TargetSummary {
        let rest = if let prescribedRestSeconds {
            L10n.format("rest {1}", format.minutesAndSeconds(prescribedRestSeconds))
        } else {
            L10n.format("default rest {1}", format.minutesAndSeconds(restPrescription.seconds))
        }
        var focusLine: String
        if let focus {
            focusLine = focus.displayName + (isFocusInferred ? " " + L10n.text("(detected)") : "") + " · " + rest
        } else {
            focusLine = rest.prefix(1).uppercased() + rest.dropFirst()
        }
        if isPrescribedByRoutine {
            focusLine += " · " + L10n.text("sets and reps from the routine")
        }

        var evidence = target.reasons.map(\.evidence)
        if case let .stalled(list) = status { evidence += list.map(\.evidence) }
        var reasons = target.reasons.map { reason in
            let context = ReasonContext(
                exercise: exercise, target: target, scheme: scheme, format: format, effortScale: effortScale
            )
            return "\(reason.instruction(context)) (\(reason.evidence.level.displayName))"
        }
        if appliedSettings == nil, !isPrescribedByRoutine, exercise.effectiveProgressionProfile != nil {
            evidence.append(ExerciseProgressionDefaults.evidence)
        }
        if exercise.effectiveProgressionProfile == .unilateral {
            reasons.append(L10n.text("Record reps for each side using the same target."))
        }
        if let warmUp = warmUpReason {
            reasons.append(warmUp)
        }
        let lastTimeLine = lastTime.map { last in
            L10n.format(
                "Last time ({1}): {2}",
                last.date.formatted(.dateTime.day().month(.abbreviated).locale(format.locale)),
                last.text(effortScale: effortScale, format: format)
            )
        } ?? L10n.text("Last time: no sets logged yet")
        return TargetSummary(
            targetLine: targetLine(format: format),
            focusLine: focusLine,
            lastTimeLine: lastTimeLine,
            status: status.text,
            isStalled: status.isStalled,
            statusExplanation: statusExplanation(format: format),
            reasons: reasons,
            stallSuggestions: stallSuggestions(format: format),
            readings: FurtherReading.readings(for: evidence)
        )
    }

    private func stallSuggestions(format: Format) -> [String] {
        guard case let .stalled(list) = status else { return [] }
        return list.enumerated().map { index, suggestion in
            "\(index + 1). \(suggestion.text(format: format)) (\(suggestion.evidence.level.displayName))"
        }
    }

    private func targetLine(format: Format) -> String {
        let targetLine: String
        if let first = target.sets.first, target.sets.contains(where: { $0.targetRPE != first.targetRPE }) {
            let sets = target.sets.map {
                RoutineExerciseTargets.SetValues(weightKg: $0.weightKg, reps: $0.reps, targetRPE: $0.targetRPE)
            }
            let lines = RoutinePrescriptionText.lines(sets, effortScale: effortScale, format: format)
            targetLine = L10n.text("Target:") + " " + lines.joined(separator: " / ")
        } else if let first = target.sets.first, target.sets.contains(where: { $0.weightKg != first.weightKg }) {
            targetLine = L10n.format(
                "Target: {1}{2} @ {3}", "", format.groupedSets(target.sets),
                effortScale.text(rpe: first.targetRPE, format: format)
            )
        } else if let first = target.sets.first {
            let weight = first.weightKg.map { format.weight($0) + " × " } ?? ""
            let reps = target.sets.map { String($0.reps) }.joined(separator: "/")
            targetLine = L10n.format(
                "Target: {1}{2} @ {3}", weight, reps, effortScale.text(rpe: first.targetRPE, format: format)
            )
        } else {
            targetLine = L10n.text("Target:") + " –"
        }
        return targetLine
    }

    /// "Stalled: your best estimated 1RM in the last 3 sessions (102 kg) does not beat the 6 before (103 kg)…".
    private func statusExplanation(format: Format) -> String? {
        guard let facts = stallFacts, status != .notEnoughData else { return nil }
        let recent = format.weight((facts.recentBestKg * 10).rounded() / 10)
        let previous = format.weight((facts.previousBestKg * 10).rounded() / 10)
        var text: String
        switch status {
        case .progressing:
            text = L10n.format(
                "Progressing: your best estimated 1RM in the last {1} sessions ({2}) beats the {3} before ({4}).",
                facts.recentSessions, recent, facts.previousSessions, previous
            )
        case .holding:
            text = L10n.format(
                "Holding: your best estimated 1RM in the last {1} sessions ({2}) does not beat the {3} before ({4}), "
                    + "but you are meeting your targets, so keep going.",
                facts.recentSessions, recent, facts.previousSessions, previous
            )
        case .stalled:
            text = L10n.format(
                "Stalled: your best estimated 1RM in the last {1} sessions ({2}) does not beat the {3} before ({4}), "
                    + "and you missed the target in {5} of them.",
                facts.recentSessions, recent, facts.previousSessions, previous, facts.misses
            )
            if let shortfall = facts.lastShortfall, shortfall > 0 {
                text += " " + (shortfall == 1
                    ? L10n.text("Last time you were 1 rep short.")
                    : L10n.format("Last time you were {1} reps short.", shortfall))
            }
        case .notEnoughData:
            return nil
        }
        return text + " (\(ProgressionEvidence.stallHeuristics.level.displayName))"
    }

    /// Why the warm-up sets are there, when there are any.
    private var warmUpReason: String? {
        let warmUps = sets.filter(\.isWarmUp)
        guard !warmUps.isEmpty else { return nil }
        let count = warmUps.count
        let level = WarmUpEvidence.specific.level.displayName
        if isPrimed {
            return L10n.format(
                "Warm-up: one set close to today's load, because these muscles are already warm from earlier "
                    + "exercises. ({1})",
                level
            )
        }
        return L10n.format(
            "Warm-up: {1} sets with few reps, from light to close to today's load, so the work sets start ready but "
                + "fresh. They do not count for progress. ({2})",
            count, level
        )
    }
}
