/// Built-in movement profiles used to choose automatic progression defaults.
public enum ExerciseProgressionProfile: String, CaseIterable, Codable, Hashable, Sendable {
    case primary, deadlift, compound, unilateral
    case bodyweightStrength, bodyweightAccessory, assistedBodyweight
    case isolation, highRepAccessory, dynamicCore
    case isometric, power, conditioning
}
