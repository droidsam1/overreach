import Domain
import Foundation

/// Whether recent cycles are within the FIGO bleeding parameters (`cycle-regularity`,
/// `docs/design/cycle-implementation.md` S8). Not a diagnosis. Pure function.
public enum CycleRegularity {
    public static let evidence = EvidenceReference(key: "cycle-regularity", level: .limited)
    /// Heuristic: complete cycles needed before any label.
    public static let minimumLengths = 3
    public static let regularLengths = 24...38
    public static let maximumBleedingDays = 8
    /// Longest minus shortest at `narrowSpreadAges`.
    public static let narrowSpread = 7
    /// Longest minus shortest at other labelled and unknown ages.
    public static let wideSpread = 9
    public static let narrowSpreadAges = 26...41
    /// No label outside these ages.
    public static let labelledAges = 18...45

    public enum Reason: Hashable, Sendable {
        case lengthOutOfRange, variableLength, longBleeding

        public var evidence: EvidenceReference { CycleRegularity.evidence }
    }

    public enum Summary: Hashable, Sendable {
        case regular
        case irregular([Reason])
        case notEnoughData
        case notApplicable
    }

    public static func assess(
        history: CycleHistory, birthYear: Int?, mode: CycleTrackingMode, pregnancyOrBreastfeeding: Bool = false,
        calendar: Calendar = .current
    ) -> Summary {
        let age = CycleAge(birthYear: birthYear, year: history.today.year)
        guard mode == .naturalCycle, !pregnancyOrBreastfeeding,
              age.map({ labelledAges.contains($0.years) }) ?? true else { return .notApplicable }
        let lengths = history.usableRecentDays
        guard lengths.count >= minimumLengths, let shortest = lengths.min(), let longest = lengths.max(),
              let first = history.recent.first?.start else { return .notEnoughData }
        let spread = age.map { narrowSpreadAges.contains($0.years) } == true ? narrowSpread : wideSpread
        var reasons: [Reason] = []
        if !lengths.allSatisfy(regularLengths.contains) { reasons.append(.lengthOutOfRange) }
        if longest - shortest > spread { reasons.append(.variableLength) }
        let longBleeding = history.bleedingRuns(calendar: calendar).contains { run in
            run.lowerBound >= first
                && CyclePhaseEstimator.days(from: run.lowerBound, to: run.upperBound, calendar: calendar)
                    >= maximumBleedingDays
        }
        if longBleeding { reasons.append(.longBleeding) }
        return reasons.isEmpty ? .regular : .irregular(reasons)
    }
}
