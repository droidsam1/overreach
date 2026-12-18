import Analytics
import Domain
import PresentationKit

extension StrengthPerformanceOption {
    public var progressionStatus: String {
        switch status {
        case .notEnoughData: L10n.text("Progression status: insufficient comparable history")
        case .progressing: L10n.text("Progression status: progressing")
        case .holding: L10n.text("Progression status: holding")
        case .stalled: L10n.text("Progression status: stall finding")
        }
    }

    public func baselinePrescription(format: Format) -> String? {
        guard !target.reasons.contains(.noHistory), !target.sets.isEmpty,
              target.sets.allSatisfy({ set in
                  guard let weight = set.weightKg else { return false }
                  return weight.isFinite && weight >= 0 && set.reps > 0
              }) else { return nil }
        let prescription = target.sets.compactMap { set in
            set.weightKg.map { L10n.format("{1} × {2}", format.weight($0), String(set.reps)) }
        }.joined(separator: ", ")
        return L10n.format("Baseline progression prescription: {1}", prescription)
    }

    public var targetEvidence: String? {
        let levels = Set(target.reasons.map(\.evidence.level)).sorted().map(\.displayName)
        guard !levels.isEmpty else { return nil }
        return L10n.format("Evidence: {1}", levels.joined(separator: ", "))
    }
}
