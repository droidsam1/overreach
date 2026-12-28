import Domain
import PresentationKit
import Testing

struct MuscleBalanceAuditTests {
    @Test func personalRolloutSelectsOnlyReviewedRules() {
        let reference = EvidenceReference(key: "muscle-balance-maintenance", level: .heuristic)
        let findings = MuscleBalanceFinding.Rule.allCases.map { MuscleBalanceFinding(rule: $0, evidence: reference) }
        let rows = MuscleBalanceAudit.rows(for: findings)

        #expect(rows.map(\.id) == [
            "highVolume", "veryHighVolume", "highSessionVolume", "missingPullPattern",
            "noHamstringWork", "laggingMuscle", "emptyRegion",
        ])
    }

    @Test func plannedShortfallIsAReviewCue() {
        let finding = MuscleBalanceFinding(
            rule: .lowVolume, muscle: .triceps, measuredSets: 3,
            evidence: EvidenceReference(key: "muscle-balance-maintenance", level: .heuristic)
        )
        #expect(MuscleBalanceAudit.rows(for: [finding]).isEmpty)
        let row = MuscleBalanceAudit.rows(for: [finding], planned: true).first
        #expect(row?.text.contains("Plan: 3") == true)
        #expect(row?.dismissAccessibilityLabel.contains("Plan: 3") == true)
    }
}
