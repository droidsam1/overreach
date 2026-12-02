/// Built-in movement profiles used to choose automatic progression defaults.
public enum ExerciseProgressionProfile: Hashable, Sendable {
    case primary, deadlift, compound, unilateral
    case bodyweightStrength, bodyweightAccessory
    case isolation, highRepAccessory, dynamicCore
    case isometric, power, conditioning
}
