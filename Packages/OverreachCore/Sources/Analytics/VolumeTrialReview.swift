import Domain
import Foundation

/// Descriptive follow-up of the saved choice. A change in reps cannot establish causation or muscle growth.
public enum VolumeTrialReview {
    public struct Window: Sendable {
        public let baseline: Date
        public let start: Date
        public let end: Date
        public let weeks: Int
        public let exercise: UUID
        public let routine: UUID
        public let originalSets: Int
        public let plannedSets: Int
    }

    public enum Result: Sendable {
        case improved, worse, indeterminate
    }

    public struct Reading: Sendable {
        public let window: Window
        public let completedSets: Int
        public let missedWeeks: Int
        public let result: Result
        public let comparison: MuscleBlockComparison.Outcome
    }

    public static func window(_ trial: VolumeTrial, calendar: Calendar) -> Window? {
        let entries = trial.entries.sorted { $0.week < $1.week }
        guard let first = entries.first, let last = entries.last, (1...4).contains(entries.count),
              (1...52).contains(first.week), last.week <= 52,
              entries.map(\.week) == Array(first.week...last.week),
              let change = first.variant.exercises.first, first.variant.exercises.count == 1,
              let original = change.expectedWorkingSets, (1...20).contains(original),
              let planned = change.workingSets, (1...20).contains(planned), abs(planned - original) == 1,
              entries.allSatisfy({
                  $0.variant.routineID == first.variant.routineID && $0.variant.exercises == first.variant.exercises
              }) else { return nil }
        let start = trial.blockStart.adding(days: (first.week - 1) * 7, calendar: calendar).startDate(in: calendar)
        guard let end = calendar.date(byAdding: .day, value: entries.count * 7, to: start),
              let baseline = calendar.date(byAdding: .day, value: -entries.count * 7, to: start) else { return nil }
        return Window(baseline: baseline, start: start, end: end, weeks: entries.count,
                      exercise: change.exerciseID, routine: first.variant.routineID,
                      originalSets: original * entries.count, plannedSets: planned * entries.count)
    }

    // The follow-up needs the saved plan, observations and explicit confirmation context.
    // swiftlint:disable:next function_parameter_count
    public static func evaluate(
        _ trial: VolumeTrial, blocks: [TrainingBlock], sessions: [StrengthSession],
        exercises: [UUID: Exercise], match: MuscleBlockComparison.Match?, confirmsCoverage: Bool,
        confirmsContext: Bool, now: Date, calendar: Calendar
    ) -> Reading? {
        guard let window = window(trial, calendar: calendar), now >= window.end else { return nil }
        let completed = sessions.filter {
            $0.startedAt >= window.start && $0.startedAt < window.end && $0.routineID == window.routine
                && $0.isCompleted(through: now)
        }
        let count = completed.flatMap(\.entries).filter { $0.exerciseID == window.exercise }
            .reduce(0) { $0 + $1.sets.filter(\.isWorking).count }
        let missed = (0..<window.weeks).filter { week in
            guard let start = calendar.date(byAdding: .day, value: week * 7, to: window.start),
                  let end = calendar.date(byAdding: .day, value: (week + 1) * 7, to: window.start) else { return true }
            return !completed.contains { $0.startedAt >= start && $0.startedAt < end
                && $0.entries.contains { $0.exerciseID == window.exercise && $0.sets.contains(where: \.isWorking) } }
        }.count
        let unavailable = MuscleBlockComparison.Outcome.unavailable(.incompleteCoverage)
        var comparison = unavailable
        var result = Result.indeterminate
        if trial.matches(in: blocks), missed == 0, confirmsCoverage, confirmsContext,
           let match, let exercise = exercises[window.exercise],
           let muscle = exercise.primaryMuscles.min(by: { $0.rawValue < $1.rawValue }) {
            func block(_ start: Date) -> MuscleBlockComparison.Block {
                let weeks = (0..<window.weeks).compactMap { calendar.date(byAdding: .weekOfYear, value: $0, to: start) }
                return .init(start: start, weeks: window.weeks, coveredWeeks: Set(weeks), context: "confirmed")
            }
            comparison = MuscleBlockComparison.evaluate(block(window.baseline), block(window.start), query: .init(
                muscle: muscle, anchor: window.exercise, match: match,
                sessions: comparisonSessions(sessions, window: window),
                exercises: exercises, now: now, calendar: calendar, trialAligned: true
            ))
            if case let .compared(left, right) = comparison,
               let before = left.medianReps, let after = right.medianReps {
                result = after > before ? .improved : after < before ? .worse : .indeterminate
            }
        }
        return Reading(window: window, completedSets: count, missedWeeks: missed,
                       result: result, comparison: comparison)
    }

    private static func fullyPerformed(_ target: RecordedExerciseTarget, in entry: ExerciseEntry) -> Bool {
        guard let links = target.performedSetIDs, Set(links.keys) == Set(target.sets.indices),
              Set(links.values).count == target.sets.count else { return false }
        let working = Set(entry.sets.filter(\.isWorking).map(\.id))
        return Set(links.values).isSubset(of: working)
    }

    /// Only this comparison may use a fully performed, explicitly scheduled trial target.
    /// The stored sessions and their normal progression eligibility remain unchanged.
    private static func comparisonSessions(_ sessions: [StrengthSession], window: Window) -> [StrengthSession] {
        sessions.map { session in
            guard session.startedAt >= window.start, session.startedAt < window.end else { return session }
            var copy = session
            for index in copy.entries.indices {
                let entry = copy.entries[index]
                guard entry.exerciseID == window.exercise else { continue }
                copy.entries[index].countsForProgression = false
                guard session.routineID == window.routine, session.rotationCap == nil,
                      var target = entry.recordedStrengthTarget,
                      !target.differentEquipment, target.sets.count * window.weeks == window.plannedSets,
                      fullyPerformed(target, in: entry)
                else { continue }
                let isTrialTarget = window.plannedSets > window.originalSets
                    ? target.isVolumeTrialIncrease == true && target.isReducedDay != true
                    : target.isVolumeTrialReduction == true && target.isVolumeTrialIncrease != true
                guard isTrialTarget else { continue }
                target.isReducedDay = false
                copy.entries[index].recordedStrengthTarget = target
                copy.entries[index].countsForProgression = true
            }
            return copy
        }
    }
}
