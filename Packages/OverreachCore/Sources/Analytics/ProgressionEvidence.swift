import Domain

/// Evidence behind the progression engine. Keys match entries in `docs/evidence.md` (ADR-0012).
public enum ProgressionEvidence {
    /// First-exposure defaults, effort gate and first load step are product heuristics.
    public static let firstExposure = EvidenceReference(key: "first-progression", level: .heuristic)
    /// Load progression and rep progression give similar hypertrophy and strength (Plotkin et al. 2022).
    public static let loadOrRepProgression = EvidenceReference(key: "progression-load-or-reps", level: .moderate)
    /// Hypertrophy improves closer to failure; strength similar across a wide RIR range (Robinson et al. 2024).
    public static let proximityToFailure = EvidenceReference(key: "proximity-to-failure", level: .strong)
    /// RPE = 10 − reps in reserve; load at a given reps × RPE from the estimated 1RM (Zourdos et al. 2016).
    public static let rirBasedRPE = EvidenceReference(key: "rir-based-rpe", level: .moderate)
    /// Autoregulated and percentage-based load prescription give similar strength gains (Hickmott et al. 2022).
    public static let autoregulation = EvidenceReference(key: "autoregulation-load", level: .moderate)
    /// e1RM from sets of ≤ 12 reps; RIR estimates get less accurate in high-rep sets (Halperin et al. 2022).
    public static let estimatedOneRepMax = EvidenceReference(key: "e1rm-estimation", level: .limited)
    /// Weekly volume has a dose-response with diminishing returns; fractional sets fit best (Pelland et al.).
    public static let volumeDoseResponse = EvidenceReference(key: "volume-dose-response", level: .strong)
    /// Sets count toward weekly volume from RPE 6 (≈ 4 RIR): a default within a gradual dose-response
    /// (Robinson et al. 2024; Pelland et al. 2026).
    public static let effectiveSetThreshold = EvidenceReference(key: "effective-set-threshold", level: .heuristic)
    /// Deload definition and design principles from expert consensus (Bell et al. 2023, Delphi).
    public static let deloadDesign = EvidenceReference(key: "deload-design", level: .limited)
    /// One-RPE-lower optional first session after a strength break; no validated return dose or ramp.
    public static let returnSessionDose = EvidenceReference(key: "return-session-dose", level: .heuristic)
    /// A 1-week training break mid-programme reduced strength gains, no effect on hypertrophy (Coleman 2024).
    public static let deloadCost = EvidenceReference(key: "deload-cost", level: .moderate)
    /// Stall window, miss counts, resets, increment checks, variation swaps: coaching defaults.
    public static let equipmentAdjustedTarget = EvidenceReference(key: "equipment-adjusted-target", level: .heuristic)

    /// An easier next target after half or more of the sets were far above the target effort.
    public static let highEffortReduction = EvidenceReference(key: "high-effort-reduction", level: .heuristic)
    public static let linearEffortHold = EvidenceReference(key: "linear-effort-hold", level: .heuristic)
    public static let stallHeuristics = EvidenceReference(key: "stall-heuristics", level: .heuristic)
    /// Sustained recovery signals only reinforce a deload that training suggests (Meeusen 2013, Bellenger 2016).
    public static let deloadRecoverySignals = EvidenceReference(key: "deload-recovery-signals", level: .limited)
    /// Life stress adds to the load the body recovers from and can explain low HRV; it changes the week proposed.
    public static let deloadLifeStress = EvidenceReference(key: "deload-life-stress", level: .limited)
    /// Rising RPE at the same load and reps as a fatigue signal.
    public static let rpeCreep = EvidenceReference(key: "rpe-creep", level: .heuristic)
    /// Last week's load against the usual week (uncoupled); a weak signal, never an injury-risk measure.
    public static let weeklyLoadChange = EvidenceReference(key: "weekly-load-change", level: .heuristic)
    /// Run effort from the heart-rate reserve, in session-RPE units, and the sum with lifting load.
    public static let runEffortFromHeartRate = EvidenceReference(key: "run-effort-heart-rate", level: .heuristic)
    /// Typical effort stands in for a missing one; under half of a window measured suppresses the comparison.
    public static let loadEffortCoverage = EvidenceReference(key: "load-effort-coverage", level: .heuristic)
    /// Trained lifters deload about every 5–6 weeks, reducing volume and load (Rogerson et al. 2024, survey).
    public static let deloadPractice = EvidenceReference(key: "deload-practice", level: .limited)
}
