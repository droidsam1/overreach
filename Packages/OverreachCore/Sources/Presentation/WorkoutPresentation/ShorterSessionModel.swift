import Foundation
import Observation

/// The shorter-session flow owns selections; the logger remains the single owner of workout edits.
@MainActor
@Observable
public final class ShorterSessionModel {
    private let workout: WorkoutModel
    public var minutes = 25
    public var protected: Set<UUID> = []
    public var allowOmission = false

    public init(workout: WorkoutModel) { self.workout = workout }

    public var exercises: [DraftExercise] { workout.exercises }
    public var preview: ShorterSessionPreview {
        workout.shorterSessionPreview(minutes: minutes, protected: protected, allowOmission: allowOmission)
    }

    public func protect(_ id: UUID, selected: Bool) {
        if selected { protected.insert(id) } else { protected.remove(id) }
    }

    public func apply() -> Bool { workout.applyShorterSession(preview) }
}
