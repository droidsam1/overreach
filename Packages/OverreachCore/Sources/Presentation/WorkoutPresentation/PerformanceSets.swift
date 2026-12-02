import Domain
import PresentationKit

extension DraftExercise {
    /// Selects the editor even when resuming older drafts of an exercise.
    public var performanceProfile: ExerciseProgressionProfile? {
        guard !isPrescribedByRoutine, appliedSettings == nil else { return nil }
        let profile = ExerciseCatalog.progressionProfile(of: exercise.id)
        switch profile {
        case .isometric, .conditioning:
            // Drafts from before time and distance fields keep their original rep editor.
            return sets.contains { $0.reps != nil } ? nil : profile
        case .power: return .power
        default: return nil
        }
    }

    public var usesDuration: Bool { performanceProfile == .isometric || performanceProfile == .conditioning }
    public var usesDistance: Bool { performanceProfile == .conditioning }

    public var performanceGuidance: String? {
        switch performanceProfile {
        case .isometric:
            L10n.text("Keep your position steady. When a minute feels easy, try a harder variation.")
        case .conditioning:
            L10n.text("Compare distance at the same time and effort, or build time gradually.")
        case .power:
            L10n.text("Keep each rep fast and controlled. End the set when speed or technique drops.")
        default:
            nil
        }
    }
}
