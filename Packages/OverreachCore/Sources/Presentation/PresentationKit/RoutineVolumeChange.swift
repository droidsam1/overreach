import Domain
import Foundation

/// A change to a regular routine, based on the prescription seen when the report opened.
public struct RoutineVolumeChange: Hashable, Sendable {
    let routine: Routine
    let exerciseID: UUID
    let scheme: ProgressionScheme
    public let combinedSets: Int
    public let label: String

    public var originalSets: Int { scheme.sets }

    public func apply(
        sets: Int, to routines: any RoutineRepository, backup: (any BackupService)?, now: Date
    ) async -> Bool {
        guard sets > 0, sets < originalSets else { return false }
        do {
            guard var latest = try await routines.allRoutines().first(where: { $0.id == routine.id }),
                  latest == routine else { return false }
            let rest = latest.prescriptionDetails(for: exerciseID)?.restSeconds
            let updated: ProgressionScheme = switch scheme {
            case let .doubleProgression(_, min, max, rpe):
                .doubleProgression(sets: sets, minReps: min, maxReps: max, targetRPE: rpe)
            case let .linearLoad(_, reps, rpe): .linearLoad(sets: sets, reps: reps, targetRPE: rpe)
            case let .repCycle(_, blocks, rpe): .repCycle(sets: sets, repBlocks: blocks, targetRPE: rpe)
            case let .rpeBased(_, reps, rpe): .rpeBased(sets: sets, reps: reps, targetRPE: rpe)
            }
            var prescriptions = latest.prescriptions.filter { $0.exerciseID != exerciseID }
            prescriptions.append(RoutinePrescription(exerciseID: exerciseID, scheme: updated, restSeconds: rest))
            latest.setPrescriptions(prescriptions)
            try await routines.save(latest)
            await backup?.backUpIfConfigured(now: now)
            return true
        } catch {
            return false
        }
    }
}
