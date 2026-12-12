import Analytics
import Domain
import Foundation
import PresentationKit

/// The same resolved prescription used by Train, including scoped variants and day caps.
public struct DeloadSessionPreview: Hashable, Sendable {
    public struct Row: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let title: String
        public let reference: String
        public let deload: String
    }

    public let heading: String
    public let reason: String?
    public let rows: [Row]
    public static let maximumExercises = 6

    struct Input {
        let heading: String
        let routine: Routine
        let sessions: [StrengthSession]
        let exercises: [Exercise]
        let settings: [UUID: ProgressionSettings]
        let context: RoutineExerciseTargets.Context
        let format: Format
        let effortScale: EffortScale
        var maintenance: StrengthMaintenanceIntent?
        var day: CalendarDay?
    }

    static func make(_ input: Input) -> DeloadSessionPreview? {
        let catalog = Dictionary(input.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rows = input.routine.exerciseIDs.compactMap { id -> Row? in
            guard let exercise = catalog[id] else { return nil }
            let cap = input.day.flatMap {
                StrengthMaintenance.setsCap(intent: input.maintenance, day: $0,
                                            routineID: input.routine.id, exerciseID: id)
            }
            let context = RoutineExerciseTargets.Context(
                routine: input.context.routine, focus: input.context.focus, dose: input.context.dose,
                maximumRPE: input.context.maximumRPE, weightUnit: input.context.weightUnit,
                maintenanceSets: cap
            )
            let resolved = RoutineExerciseTargets.resolve(
                exercise, sessions: input.sessions, stored: input.settings[id], context: context
            )
            let override = input.context.dose.exerciseOverride(for: id)
            let lines = override?.omitted == true ? [L10n.text("Omitted")]
                : RoutinePrescriptionText.lines(resolved.sets, effortScale: input.effortScale, format: input.format)
            let text = lines.joined(separator: "; ")
            let adapted = input.context.dose.isAdaptedRoutine ? L10n.text("Adapted workout") + " · " + text
                : L10n.format("Deload · {1}", text)
            return Row(id: id, title: exercise.displayName,
                       reference: reference(exercise, input: input), deload: adapted)
        }.prefix(maximumExercises)
        return rows.isEmpty ? nil : .init(heading: input.heading, reason: input.context.dose.reason, rows: Array(rows))
    }

    private static func reference(_ exercise: Exercise, input: Input) -> String {
        if let exposure = ExerciseExposure.history(of: exercise.id, in: input.sessions).last,
           let reps = exposure.setsAtWorkingWeight.compactMap(\.reps).max() {
            let volume = "\(exposure.sets.count) × \(reps)"
            let text = exposure.workingWeightKg > 0 ? volume + " · " + input.format.weight(exposure.workingWeightKg)
                : volume
            return L10n.format("Last time · {1}", text)
        }
        let original = RoutineExerciseTargets.resolve(
            exercise, sessions: input.sessions, stored: input.settings[exercise.id],
            context: .init(routine: input.routine, focus: input.routine.focus, maximumRPE: input.context.maximumRPE,
                           weightUnit: input.format.weightUnit)
        )
        return L10n.text("Original routine") + " · " + RoutinePrescriptionText.lines(
            original.sets, effortScale: input.effortScale, format: input.format
        ).joined(separator: "; ")
    }
}
