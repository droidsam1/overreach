import Analytics
import Domain
import Foundation
import PresentationKit

extension HistoryModel {
    static func historyLoadOutcome(incomplete: Bool, didRead: Bool, hasRecords: Bool) -> DiagnosticOutcome {
        if Task.isCancelled { return .cancelled }
        if incomplete { return didRead ? .partial : .failed(reason: .unavailable) }
        return hasRecords ? .succeeded : .empty
    }

    static func describe(_ set: WorkoutSet, format: Format) -> String {
        var parts: [String] = []
        if let weight = set.weightKg { parts.append(format.weight(weight)) }
        if let reps = set.reps { parts.append("× \(reps)") }
        if let seconds = set.durationSeconds { parts.append(L10n.format("{1} s", format.number(seconds))) }
        if let meters = set.distanceMeters { parts.append(L10n.format("{1} m", format.number(meters))) }
        if let rpe = set.rpe { parts.append("@ \(format.number(rpe))") }
        if set.kind != .working { parts.append("(\(set.kind.displayName.lowercased()))") }
        return parts.joined(separator: " ")
    }

    static func estimatedOneRepMax(of set: WorkoutSet) -> Double? {
        guard set.isWorking, set.hasComparableExecution, let weight = set.weightKg, let reps = set.reps
        else { return nil }
        return LoadPrescription.estimatedOneRepMax(weightKg: weight, reps: reps, rpe: set.rpe)
    }
}
