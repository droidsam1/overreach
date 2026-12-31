import Domain
import Testing
@testable import Analytics

struct IntraSessionAdjustmentTests {
    private let target = PlannedSet(weightKg: 100, reps: 8, targetRPE: 8)

    private func observation(
        _ effort: Double?, reps: Int = 8, weight: Double = 100, target: PlannedSet? = nil
    ) -> IntraSessionAdjustment.Observation {
        .init(target: target ?? self.target, weightKg: weight, reps: reps, rpe: effort)
    }

    private func suggest(
        _ recent: [IntraSessionAdjustment.Observation], step: Double = 2.5,
        range: ClosedRange<Int>? = nil, allowsIncrease: Bool = true
    ) -> IntraSessionAdjustment.Proposal? {
        IntraSessionAdjustment.suggest(
            next: target, recent: recent, incrementKg: step,
            repRange: range, allowsIncrease: allowsIncrease
        )
    }

    @Test func everyProposalNamesTheRuleRevisionThatMadeIt() {
        let expected = PolicyRevision(family: "strength.next-set-adjustment", revision: 2)
        let reduction = suggest([observation(10)])
        let increase = suggest([observation(7), observation(6.5)])
        let rest = suggest([observation(9.5)])
        let manualEdit = suggest([observation(10)], step: 20)
        #expect(reduction?.policy == expected)
        #expect(increase?.policy == expected)
        #expect(rest?.policy == expected)
        #expect(manualEdit?.policy == expected)
    }

    @Test func immediateReductionDoesNotRequireTwoRatings() {
        for effort: Double? in [10, nil] {
            let result = suggest([observation(effort, reps: 7)])
            #expect(result?.target.weightKg == 90)
            #expect(result?.reason == .immediateReduction)
            #expect(result?.target.reps == 8)
        }
        #expect(suggest([observation(10)])?.target.weightKg == 90)
        let lowerTarget = PlannedSet(weightKg: 100, reps: 8, targetRPE: 7)
        let result = IntraSessionAdjustment.suggest(
            next: lowerTarget,
            recent: [observation(9, target: lowerTarget)], incrementKg: 2.5,
            repRange: nil, allowsIncrease: true
        )
        #expect(result?.reason == .immediateReduction)
    }

    @Test func repeatedOvershootsReduceAndSingleOvershootOffersRest() {
        #expect(suggest([observation(9.5)])?.reason == .restBeforeNextSet)
        let result = suggest([observation(9.5), observation(9.5)])
        #expect(result?.reason == .repeatedHighEffort)
        #expect(result?.target.weightKg == 95)
        #expect(suggest([observation(9), observation(9)]) == nil)
    }

    @Test func easyPairMustHaveStableOrFallingEffort() {
        #expect(suggest([observation(7)]) == nil)
        #expect(suggest([observation(6.5), observation(7)]) == nil)
        let result = suggest([observation(7), observation(6.5)])
        #expect(result?.reason == .repeatedLowEffort)
        #expect(result?.target.weightKg == 102.5)
        #expect(suggest([observation(7), observation(7)], allowsIncrease: false) == nil)
        #expect(suggest([observation(10)], allowsIncrease: false)?.target.weightKg == 90)
    }

    @Test func missingNeighborsAndChangedPrescriptionsBreakPair() {
        #expect(suggest([observation(7), observation(nil), observation(7)]) == nil)
        let changed = PlannedSet(weightKg: 100, reps: 9, targetRPE: 8)
        #expect(suggest([observation(7, target: changed), observation(7)]) == nil)
        #expect(suggest([observation(7, weight: 99), observation(7)]) == nil)
        #expect(suggest([observation(10, weight: 99)]) == nil)
        #expect(suggest([observation(7, reps: 7), observation(7)]) == nil)
    }

    @Test func coarseEquipmentUsesRepRangeOrManualEdit() {
        let hard = [observation(10)]
        #expect(suggest(hard, step: 20)?.reason == .editNextSet)
        #expect(suggest(hard, step: 20, range: 6...12)?.target.reps == 6)
        let high = [observation(9.5), observation(9.5)]
        #expect(suggest(high, step: 20, range: 6...12)?.target.reps == 7)
        let easy = [observation(7), observation(7)]
        #expect(suggest(easy, step: 10, range: 6...12)?.target.reps == 9)
        #expect(suggest(easy, step: 10, range: 6...8)?.reason == .editNextSet)
    }

    @Test func reductionChoosesNearestAndBreaksTiesTowardLighter() {
        let result = suggest([observation(9.5), observation(9.5)], step: 10)
        #expect(result?.target.weightKg == 90)
        #expect(suggest([observation(10)], step: 3)?.target.weightKg == 90)
        #expect(suggest([observation(9.5), observation(9.5)], step: 3)?.target.weightKg == 96)
    }

    @Test func extraRepsBreakTheComparisonWithThePlannedSet() {
        #expect(suggest([observation(7, reps: 9), observation(7)]) == nil)
        #expect(suggest([observation(10, reps: 9)]) == nil)
    }

    @Test func decimalEquipmentStepHonorsExactPercentageBoundary() {
        let prescription = PlannedSet(weightKg: 2, reps: 8, targetRPE: 8)
        let easy = observation(7, weight: 2, target: prescription)
        let result = IntraSessionAdjustment.suggest(
            next: prescription, recent: [easy, easy], incrementKg: 0.1,
            repRange: nil, allowsIncrease: true
        )
        #expect(result?.target.weightKg == 2.1)
        #expect(result?.reason == .repeatedLowEffort)
    }

    @Test func invalidInputsNeverCreateLoadProposal() {
        #expect(suggest([]) == nil)
        #expect(suggest([observation(.nan)]) == nil)
        #expect(suggest([observation(11)]) == nil)
        #expect(suggest([observation(10, reps: -1)]) == nil)
        #expect(suggest([observation(10)], step: .nan)?.reason == .editNextSet)
        #expect(suggest([observation(10)], step: 0)?.reason == .editNextSet)
        let maximal = PlannedSet(weightKg: 100, reps: 8, targetRPE: 10)
        #expect(IntraSessionAdjustment.suggest(
            next: maximal, recent: [observation(10, target: maximal)],
            incrementKg: 2.5, repRange: nil, allowsIncrease: true
        ) == nil)
    }

    @Test func proposalsExposeHeuristicAndResearchEvidence() {
        let result = suggest([observation(10)])
        #expect(result?.evidence.count == 3)
        #expect(result?.evidence.contains(
            EvidenceReference(key: "intra-session-adjustment", level: .heuristic)
        ) == true)
    }
    @Test func lightCeilingBlocksEasyIncreasesAndAllowsHardReductions() {
        let target = PlannedSet(weightKg: 100, reps: 8, targetRPE: 6)
        func observationAt(_ effort: Double) -> IntraSessionAdjustment.Observation {
            .init(target: target, weightKg: 100, reps: 8, rpe: effort)
        }
        func proposal(_ effort: Double) -> IntraSessionAdjustment.Proposal? {
            IntraSessionAdjustment.suggest(next: target, recent: [observationAt(effort), observationAt(effort)],
                                           incrementKg: 2.5, repRange: nil, allowsIncrease: false)
        }
        #expect(proposal(5) == nil)
        #expect(proposal(9)?.target.weightKg == 90)
        #expect(proposal(10)?.target.weightKg == 90)
    }

    @Test func repsOnlyNeverChangesTheWeightOrIncreases() {
        for weight: Double? in [nil, 0, 20] {
            let next = PlannedSet(weightKg: weight, reps: 8, targetRPE: 7)
            func suggest(_ efforts: [Double], range: ClosedRange<Int>?) -> IntraSessionAdjustment.Proposal? {
                IntraSessionAdjustment.suggest(
                    next: next, recent: efforts.map { .init(target: next, weightKg: weight, reps: 8, rpe: $0) },
                    incrementKg: 2.5, repRange: range, allowsIncrease: true, repsOnly: true
                )
            }
            #expect(suggest([10], range: 5...8)?.target == PlannedSet(weightKg: weight, reps: 6, targetRPE: 7))
            #expect(suggest([8.5, 8.5], range: 5...8)?.target.reps == 7)
            #expect(suggest([10], range: 7...8)?.target.reps == 7)
            #expect(suggest([10], range: nil)?.reason == .editNextSet)
            #expect(suggest([5, 5], range: 5...10) == nil)
        }
    }
}
