import Domain
import Foundation

/// An unfinished workout. This versioned file is intentionally separate from backup and history formats.
struct WorkoutDraft: Codable {
    static let currentVersion = 2

    var version = currentVersion
    let id: UUID
    let startedAt: Date
    let name: String
    let notes: String
    let focus: TrainingFocus?
    let routine: Routine?
    let effortScale: EffortScale
    let exercises: [DraftExercise]
    let rest: RestTimerDraft?
    var rotationRPECap: Double?
    /// Set when the athlete chose the light workout, so rebuilt targets keep the scaled load.
    var usesLightLoad: Bool?
    var startsFromRotationHistory: Bool?
    var rotationCap: RotationAdjustment.Outcome?
    var autoAdjustPendingSets: Bool?
    var dose: WorkoutDose?
    var setsBeforeShortening: ShorterSessionUndo?
    var pairs: [ExercisePair]?
    var pairNotice: String?
    var recommendationLog: RecommendationLog?
    /// The session option chosen on Today (`cycle-symptoms`); optional so older drafts still load.
    var cycleOption: CycleSessionOption?

    var isSupported: Bool {
        (1...Self.currentVersion).contains(version)
            && ExercisePair.valid(pairs ?? [], in: exercises.map { $0.exercise.id })
    }
}

struct RestTimerDraft: Codable {
    let setID: DraftSet.ID
    let exerciseID: DraftExercise.ID
    var endsAt: Date
    var durationSeconds: Int
    var pairSuggestion: String?
    var pairNextName: String?
}
