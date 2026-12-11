import Analytics
import Domain
import Foundation

/// Reads the editable plan once; the same snapshot validates confirmation against concurrent edits.
public struct MaintenancePlanning: Sendable {
    public struct Projection: Sendable {
        public var before = 0.0
        public var after = 0.0
        public let isDated: Bool
    }
    public struct Snapshot: Equatable, Sendable {
        public let profile: AthleteProfile
        public let routines: [Routine]
        public let exercises: [Exercise]
        public let settings: [UUID: ProgressionSettings]

        public func replacingProfile(_ profile: AthleteProfile) -> Snapshot {
            Snapshot(profile: profile, routines: routines, exercises: exercises, settings: settings)
        }

        public func doses(exerciseIDs: Set<UUID>) -> [StrengthMaintenanceDose] {
            StrengthMaintenance.preview(
                routines: routines, settings: settings, exerciseIDs: exerciseIDs,
                exercises: Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            ).doses
        }

        public func muscles(for doses: [StrengthMaintenanceDose]) -> Set<MuscleGroup> {
            StrengthMaintenance.scopedMuscles(
                doses: doses, routines: routines.filter { $0.kind == nil || $0.kind == .strength },
                exercises: Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            )
        }

        /// A rotation's average week, or the actual dated assignments in the first seven days.
        /// A missing schedule is unknown, never an assumed weekly training frequency.
        public func weeklySets(doses: [StrengthMaintenanceDose], start: CalendarDay, intentEnd: CalendarDay,
                               calendar: Calendar) -> Projection? {
            let end = start.adding(days: 6, calendar: calendar)
            let dated = profile.goal?.scheduledStrength.filter { start <= $0.day && $0.day <= end } ?? []
            let counts: [UUID: Double]
            let activeCounts: [UUID: Double]
            if !dated.isEmpty {
                counts = dated.compactMap(\.routineID).reduce(into: [:]) { $0[$1, default: 0] += 1 }
                activeCounts = dated.filter { $0.day <= intentEnd }.compactMap(\.routineID)
                    .reduce(into: [:]) { $0[$1, default: 0] += 1 }
            } else if let block = profile.declaredBlocks.last(where: {
                $0.isDeclared && $0.start <= start && !$0.routineIDs.isEmpty
                    && ($0.end(calendar: calendar).map { start < $0 } ?? true)
            }) {
                counts = Dictionary(block.routineIDs.map { ($0, Double(block.sessionsPerWeek ?? block.routineIDs.count)
                    / Double(block.routineIDs.count)) }, uniquingKeysWith: +)
                activeCounts = counts
            } else {
                return nil
            }
            guard Set(counts.keys).isSubset(of: Set(routines.map(\.id))) else { return nil }
            let base = self.doses(exerciseIDs: Set(doses.map(\.exerciseID)))
            return base.reduce(into: Projection(isDated: !dated.isEmpty)) { sum, row in
                let count = counts[row.routineID, default: 0]
                let active = activeCounts[row.routineID, default: 0]
                let edited = doses.first { $0.routineID == row.routineID && $0.exerciseID == row.exerciseID }
                sum.before += Double(row.originalSets) * count
                sum.after += Double(edited?.sets ?? row.originalSets) * active
                    + Double(row.originalSets) * (count - active)
            }
        }
    }

    private let profiles: any ProfileRepository
    private let routines: any RoutineRepository
    private let exercises: any ExerciseRepository
    private let progression: any ProgressionSettingsRepository

    public init(profiles: any ProfileRepository, routines: any RoutineRepository,
                exercises: any ExerciseRepository, progression: any ProgressionSettingsRepository) {
        self.profiles = profiles
        self.routines = routines
        self.exercises = exercises
        self.progression = progression
    }

    public func snapshot() async throws -> Snapshot {
        let profile = try await profiles.profile()
        let routines = try await routines.allRoutines().sorted { $0.id.uuidString < $1.id.uuidString }
        let exercises = try await exercises.allExercises().sorted { $0.id.uuidString < $1.id.uuidString }
        let settings = try await progression.allProgressionSettings()
        return Snapshot(profile: profile, routines: routines, exercises: exercises, settings: settings)
    }
}
