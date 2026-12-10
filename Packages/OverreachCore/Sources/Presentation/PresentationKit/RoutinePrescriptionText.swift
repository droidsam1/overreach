import Analytics
import Domain
import Foundation

public enum RoutinePrescriptionText {
    public static func lines(
        _ sets: [RoutineExerciseTargets.SetValues], effortScale: EffortScale, format: Format
    ) -> [String] {
        var groups: [(count: Int, text: String)] = []
        for set in sets {
            var values: [String] = []
            if let weight = set.weightKg { values.append(format.weight(weight)) }
            if let reps = set.reps { values.append(L10n.format("{1} reps", reps)) }
            if let seconds = set.durationSeconds { values.append(L10n.format("{1} s", seconds)) }
            if let meters = set.distanceMeters { values.append(L10n.format("{1} m", meters)) }
            if let rpe = set.targetRPE { values.append(effortScale.text(rpe: rpe, format: format)) }
            let text = values.isEmpty ? L10n.text("Log during workout") : values.joined(separator: " · ")
            if let last = groups.indices.last, groups[last].text == text {
                groups[last].count += 1
            } else {
                groups.append((1, text))
            }
        }
        return groups.map { L10n.format("{1} × {2}", $0.count, $0.text) }
    }
}
