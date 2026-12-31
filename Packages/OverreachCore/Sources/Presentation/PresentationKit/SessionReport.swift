import Analytics
import Domain
import Foundation

/// What the app says about a finished session (right after finishing it, or later from History): totals, plan adherence, records and what comes
/// next. Facts and recommendations come from `SessionReviewer`.
public struct SessionReport: Identifiable, Hashable, Sendable {
    public enum Outcome: Hashable, Sendable {
        case above, onTarget, below, unfinished, noTarget
    }

    public struct Row: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let name: String
        public let outcome: Outcome
        /// "Above target: 75 kg × 10/10/9 vs 9/9/9".
        public let outcomeText: String
        /// Effort, record, status change and next target, one line each.
        public let details: [String]
    }

    public let id: UUID
    /// When the session started, to find it again in the store.
    public let startedAt: Date
    public let title: String
    /// "58 min · 18 working sets · 6240 kg".
    public let headline: String
    public let duration: String?
    public let workingSets: Int?
    public let volume: String?
    /// "On target or better in 4 of 5 exercises."
    public let adherence: String?
    /// "Volume +6 % compared with the last “Push A” (12 Nov)."
    public let comparison: String?
    /// "Effective sets: Chest 6 · Triceps 3".
    public let muscles: String?
    /// Every record of the session, in exercise order: "Bench Press: New best estimated 1RM: 82.5 kg (before 80 kg).".
    /// Empty without one. Only real records against the athlete's own history, never streaks, points or badges.
    public let achievements: [String]
    public let effortNotes: [String]
    public let routineVolumeChange: RoutineVolumeChange?
    public let rows: [Row]
    /// The same summary as plain text, to discuss it with an AI assistant.
    public let shareText: String
}

extension SessionReport {
    public init(
        review: SessionReview, effortScale: EffortScale, format: Format, goal: TrainingGoal? = nil,
        routine: Routine? = nil, settings: [UUID: ProgressionSettings] = [:]
    ) {
        let session = review.session
        let minutes = Self.durationMinutes(session.durationSeconds)
        let volume = format.weight(review.tonnageKg, maxFractionDigits: 0)
        let headline = L10n.format(
            "{1} min · {2} working sets · {3}", minutes ?? 0, review.workingSets, volume
        )
        let adherence = review.exercisesWithTarget == 0 ? nil : L10n.format(
            "On target or better in {1} of {2} exercises.", review.exercisesOnTarget, review.exercisesWithTarget
        )
        var comparison: String?
        if let previous = review.previous, let before = review.previousTonnageKg, before > 0 {
            let change = (review.tonnageKg - before) / before * 100
            let sign = change >= 0 ? "+" : "−"
            comparison = L10n.format(
                "Volume {1} compared with the last “{2}” ({3}).",
                sign + format.number(abs(change), maxFractionDigits: 0) + " %", previous.name,
                previous.startedAt.formatted(.dateTime.day().month(.abbreviated).locale(format.locale))
            )
        }
        let rows = review.exercises.map { exercise in
            Self.row(exercise, effortScale: effortScale, format: format,
                     effort: review.effortAlignment.first { $0.exerciseID == exercise.exercise.id })
        }
        let muscles = Self.muscleSummary(review.effectiveSets, format: format)
        let names = Dictionary(rows.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let change = Self.volumeChange(review, routine: routine, settings: settings, names: names)
        let effortNotes = review.routineEffort.flatMap {
            Self.effortNotes($0, names: names, format: format, editableExercise: change?.exerciseID)
        } + (review.routineEffort.isEmpty ? [] : Self.adjacentSessions(goal, session: session, format: format))

        var share = [session.name, headline]
        share += [adherence, comparison, muscles].compactMap { $0 }
        share += effortNotes
        for row in rows {
            share.append("• \(row.name): \(row.outcomeText)")
            share += row.details.map { "  – \($0)" }
        }
        let achievements = review.exercises.flatMap { exercise in
            exercise.records.map { "\(exercise.exercise.displayName): \(Self.recordText($0, format: format))" }
        }
        self.init(
            id: session.id, startedAt: session.startedAt, title: session.name, headline: headline,
            duration: minutes.map { L10n.format("{1} min", $0) },
            workingSets: review.workingSets > 0 ? review.workingSets : nil,
            volume: review.tonnageKg > 0 ? volume : nil, adherence: adherence, comparison: comparison,
            muscles: muscles, achievements: achievements, effortNotes: effortNotes, routineVolumeChange: change,
            rows: rows, shareText: share.joined(separator: "\n")
        )
    }

    public static func durationText(_ seconds: Double?) -> String? {
        durationMinutes(seconds).map { L10n.format("{1} min", $0) }
    }

    private static func durationMinutes(_ seconds: Double?) -> Int? {
        guard let seconds, seconds > 0 else { return nil }
        return Int(exactly: (seconds / 60).rounded())
    }

    private static func row(
        _ review: ExerciseReview, effortScale: EffortScale, format: Format, effort: EffortAlignment.Finding?
    ) -> Row {
        let performed = review.done.sets.compactMap { set -> PlannedSet? in
            guard let reps = set.reps else { return nil }
            return PlannedSet(weightKg: set.weightKg, reps: reps, targetRPE: set.rpe ?? 0)
        }
        let done = setsText(performed, format: format)
        let planned = review.target.map { target in
            setsText(target.sets, format: format)
        } ?? "–"
        let outcome: Outcome
        let outcomeText: String
        switch review.outcome {
        case .exceeded:
            outcome = .above
            outcomeText = L10n.format("Above target: {1} vs {2}", done, planned)
        case .met:
            outcome = .onTarget
            outcomeText = L10n.format("On target: {1}", done)
        case .below:
            outcome = .below
            outcomeText = L10n.format("Below target: {1} vs {2}", done, planned)
        case .unfinished:
            outcome = .unfinished
            outcomeText = L10n.text("Unfinished: not counted for progression")
        case .noTarget:
            outcome = .noTarget
            outcomeText = L10n.format("Done: {1}", done)
        }
        var lines = details(of: review, effortScale: effortScale, format: format)
        if let effort {
            lines.append(L10n.format(
                "Typical effort {1} · target {2}.",
                effortScale.text(rpe: (effort.typicalRPE * 2).rounded() / 2, format: format),
                effortScale.text(rpe: effort.targetRPE, format: format)
            ))
            lines.append(countsText(effort.currentSets, label: L10n.text("This workout")))
            lines.append(countsText(effort.previousSets, label: dateText(effort.previousDate, format: format)))
            lines.append(effort.direction == .harder
                ? L10n.text("Review rest, starting weight, or reps for this lift.")
                : L10n.text("Consider a small increase within the lift’s load steps or rep range."))
        }
        return Row(
            id: review.exercise.id, name: review.exercise.displayName, outcome: outcome, outcomeText: outcomeText,
            details: lines
        )
    }

    private static func countsText(_ counts: EffortAlignment.SetCounts, label: String) -> String {
        L10n.format(
            "{1} · {2} planned working sets, {3} completed · {4} of {5} comparable sets off target.",
            label, counts.planned, counts.completed, counts.offTarget, counts.comparable
        )
    }

    private static func effortNotes(
        _ review: SessionReview.RoutineEffortReview, names: [UUID: String], format: Format,
        editableExercise: UUID?
    ) -> [String] {
        let pattern = review.pattern
        let date = dateText(pattern.previousDate, format: format)
        let lifts = pattern.findings.compactMap { names[$0.exerciseID] }.joined(separator: " · ")
        guard !lifts.isEmpty else { return [] }
        var notes = [pattern.direction == .harder
            ? L10n.format("Routine review · Harder in both this workout and {1}: {2}.", date, lifts)
            : L10n.format("Routine review · Easier in both this workout and {1}: {2}.", date, lifts)]
        if let muscles = muscleSummary(review.effectiveSets, format: format) {
            notes.append(L10n.format("Affected lifts in this workout · {1}", muscles))
        }
        let protected = review.protectedExerciseIDs.compactMap { names[$0] }
        if !protected.isEmpty {
            notes.append(L10n.format("Keep these lifts as planned: {1}.", protected.joined(separator: " · ")))
        }
        if let preview = review.volumePreview, let exercise = names[preview.exerciseID] {
            if preview.exerciseID != editableExercise {
                notes.append(L10n.format(
                    "Preview for a regular day · {1}: {2} → {3} working sets. "
                        + "Affected lifts combined: {4} → {5}.",
                    exercise, preview.exerciseSets, preview.exerciseSets - 1,
                    preview.combinedSets, preview.combinedSets - 1
                ))
            }
            notes.append(L10n.text("Keep lighter-day limits."))
        }
        return notes
    }

    private static func volumeChange(
        _ review: SessionReview, routine: Routine?, settings: [UUID: ProgressionSettings], names: [UUID: String]
    ) -> RoutineVolumeChange? {
        guard let routine, routine.id == review.session.routineID else { return nil }
        for item in review.routineEffort {
            guard let preview = item.volumePreview, let name = names[preview.exerciseID],
                  let exercise = review.exercises.first(where: { $0.exercise.id == preview.exerciseID })?.exercise
            else { continue }
            let settings = ProgressionTargets.settings(
                for: exercise, stored: settings[preview.exerciseID], focus: review.session.focus,
                prescription: routine.prescription(for: preview.exerciseID)
            )
            guard !settings.isMainLift, settings.scheme.sets == preview.exerciseSets else { continue }
            return RoutineVolumeChange(
                routine: routine, exerciseID: preview.exerciseID, scheme: settings.scheme,
                combinedSets: preview.combinedSets,
                label: L10n.format("Working sets for {1} in “{2}”", name, routine.name)
            )
        }
        return nil
    }

    private static func muscleSummary(_ muscles: [MuscleGroup: Double], format: Format) -> String? {
        let sets = muscles
            .sorted { $0.value == $1.value ? $0.key.rawValue < $1.key.rawValue : $0.value > $1.value }
            .map { "\($0.key.displayName) \(format.number($0.value, maxFractionDigits: 1))" }
        return sets.isEmpty ? nil : L10n.format("Effective sets: {1}", sets.joined(separator: " · "))
    }

    private static func adjacentSessions(_ goal: TrainingGoal?, session: StrengthSession, format: Format) -> [String] {
        let day = CalendarDay(session.startedAt)
        let range = day.adding(days: -1)...day.adding(days: 1)
        let purposes: Set<PlannedRun.Purpose> = [.intervals, .threshold, .tempo, .long, .race]
        let runs = (goal?.scheduledRuns ?? []).filter {
            !$0.isOptional && !$0.isPostponed && range.contains($0.day) && purposes.contains($0.purpose)
        }.sorted { $0.day < $1.day }
        let labels = runs.map { run in
            let purpose = run.racePriority?.displayName ?? run.purpose.displayName
            return "\(purpose) · \(dateText(run.day.startDate(), format: format))"
        }
        let strengthDays = Set((goal?.scheduledStrength ?? []).filter {
            $0.routineID != nil && $0.day != day && range.contains($0.day)
        }.map(\.day)).sorted()
        let strengthDates = strengthDays.map { dateText($0.startDate(), format: format) }
        var context: [String] = []
        if !labels.isEmpty {
            context.append(L10n.format("Nearby key runs: {1}.", labels.joined(separator: " · ")))
        }
        if !strengthDates.isEmpty {
            context.append(L10n.format("Nearby planned strength: {1}.", strengthDates.joined(separator: " · ")))
        }
        return context
    }

    private static func dateText(_ date: Date, format: Format) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(format.locale))
    }

    private static func setsText(_ sets: [PlannedSet], format: Format) -> String {
        let first = sets.first?.weightKg ?? 0
        return sets.contains { ($0.weightKg ?? 0) != first } ? format.groupedSets(sets)
            : setsText(weight: first, reps: sets.map(\.reps), format: format)
    }

    private static func details(of review: ExerciseReview, effortScale: EffortScale, format: Format) -> [String] {
        var lines: [String] = []
        switch review.progressionExclusion {
        case .reducedDay:
            lines.append(L10n.text("Reduced session: not used for regular progression."))
        case .effortCap:
            lines.append(L10n.text("Effort-capped session: not used for regular progression."))
        case .differentExecutionStandard:
            lines.append(L10n.text("Different execution: not used for regular progression."))
        case .volumeTrial:
            lines.append(L10n.text("Volume trial: not used for regular progression."))
        case nil:
            break
        }
        if let average = review.averageRPE, let planned = review.target?.sets.first?.targetRPE {
            let rounded = (average * 2).rounded() / 2
            if average - planned >= 1 {
                lines.append(L10n.format(
                    "Harder than planned: {1} vs {2}.", effortScale.text(rpe: rounded, format: format),
                    effortScale.text(rpe: planned, format: format)
                ))
            } else if planned - average >= 1 {
                lines.append(L10n.format(
                    "Easier than planned: {1} vs {2}.", effortScale.text(rpe: rounded, format: format),
                    effortScale.text(rpe: planned, format: format)
                ))
            }
        }
        lines += review.records.map { recordText($0, format: format) }
        if review.statusAfter.isStalled && !review.statusBefore.isStalled {
            lines.append(L10n.text("Now stalled: next time, open its target to see why and what to try."))
        } else if review.statusBefore.isStalled && review.statusAfter == .progressing {
            lines.append(L10n.text("No longer stalled."))
        }
        if review.outcome != .unfinished,
           review.progressionExclusion == nil || review.progressionExclusion == .differentExecutionStandard,
           let first = review.nextTarget.sets.first {
            let sets = review.nextTarget.sets
            let next = sets.contains { $0.weightKg != first.weightKg }
                ? format.groupedSets(sets)
                : setsText(weight: first.weightKg ?? 0, reps: sets.map(\.reps), format: format)
            if let explanation = review.nextTarget.reasons.lazy.compactMap({
                $0.holdExplanation(for: review.exercise, target: review.nextTarget)
            }).first {
                lines.append(explanation)
            }
            lines.append(L10n.format(
                "Next time: {1} @ {2}.", next, effortScale.text(rpe: first.targetRPE, format: format)
            ))
        }
        return lines
    }

    private static func recordText(_ record: SessionRecord, format: Format) -> String {
        switch record {
        case let .estimatedOneRepMax(kg, previous):
            L10n.format(
                "New best estimated 1RM: {1} (before {2}).", format.weight((kg * 10).rounded() / 10),
                format.weight((previous * 10).rounded() / 10)
            )
        case let .repsAtWeight(weight, reps, previous):
            L10n.format("Most reps ever with {1}: {2} (before {3}).", format.weight(weight), reps, previous)
        case let .volume(kg, previous):
            L10n.format(
                "Most volume ever in one session: {1} (before {2}).",
                format.weight(kg, maxFractionDigits: 0), format.weight(previous, maxFractionDigits: 0)
            )
        }
    }

    /// "75 kg × 10/10/9", or "10/10/9" without load.
    private static func setsText(weight: Double, reps: [Int], format: Format) -> String {
        let repsText = reps.map(String.init).joined(separator: "/")
        return weight > 0 ? "\(format.weight(weight)) × \(repsText)" : repsText
    }
}

extension Format {
    /// Group adjacent identical prescriptions so mixed loads and reps remain visible in logging order.
    public func groupedSets(_ sets: [PlannedSet]) -> String {
        var groups: [(set: PlannedSet, count: Int)] = []
        for set in sets {
            if groups.last?.set == set {
                groups[groups.count - 1].count += 1
            } else {
                groups.append((set, 1))
            }
        }
        return groups.map { set, count in
            if let weight = set.weightKg, weight > 0 {
                return L10n.format("{1} × {2} at {3}", count, set.reps, self.weight(weight))
            }
            return L10n.format("{1} × {2} reps", count, set.reps)
        }.joined(separator: " · ")
    }
}
