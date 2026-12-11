import Analytics
import Foundation
import Testing

@Suite("Shorter session heuristic")
struct ShorterSessionTests {
    private func exercise(sets: Int = 6, rest: Int = 144) -> ShorterSession.ExerciseWork {
        .init(id: UUID(), rows: (0..<sets).map { _ in .init(id: UUID()) }, restSeconds: rest)
    }

    @Test func fortyFiveToTwentyFiveMinutesRemovesLaterWorkFirst() {
        let work = (0..<3).map { _ in exercise() } // 15 minutes each.
        let offer = ShorterSession.propose(work, protected: [work[0].id], budgetSeconds: 1_500,
                                          allowOmission: true)
        #expect(offer.beforeSeconds == 2_700)
        #expect(offer.afterSeconds <= 1_500)
        #expect(offer.after[0] == work[0])
        #expect(offer.after[2].rows.isEmpty)
        #expect(offer.status == .withinEstimate)
        #expect(offer.reason == ShorterSession.evidence)
    }

    @Test func protectedFloorAndExplicitLongRestCanExceedBudget() {
        let work = exercise(sets: 4, rest: 600)
        let offer = ShorterSession.propose([work], protected: [work.id], budgetSeconds: 300)
        #expect(offer.after[0].rows == Array(work.rows.prefix(2)))
        #expect(offer.afterSeconds == 660)
        #expect(offer.status == .exceedsBudget)
    }

    @Test func noPrioritiesAndInvalidBudgetsLeaveWorkUnchanged() {
        let work = [exercise()]
        for protected in [Set<UUID>(), Set([UUID()])] {
            let offer = ShorterSession.propose(work, protected: protected, budgetSeconds: 60)
            #expect(offer.after == work)
            #expect(offer.status == .needsPriorities)
        }
        for budget in [0, -1, Double.nan, Double.infinity] {
            let offer = ShorterSession.propose(work, protected: [work[0].id], budgetSeconds: budget)
            #expect(offer.after == work)
            #expect(offer.status == .invalidBudget)
        }
    }

    @Test func completedWarmUpAndManualRowsSurviveAndCompletedTimeIsExcluded() {
        let done = ShorterSession.Row(id: UUID(), isCompleted: true)
        let warm = ShorterSession.Row(id: UUID(), isWarmUp: true)
        let manual = ShorterSession.Row(id: UUID(), isFixed: true)
        let work = ShorterSession.ExerciseWork(
            id: UUID(), rows: [done, warm, manual] + (0..<4).map { _ in .init(id: UUID()) }, restSeconds: 90
        )
        let offer = ShorterSession.propose([work], protected: [work.id], budgetSeconds: 1, allowOmission: true)
        #expect(offer.after[0].rows == Array(work.rows.prefix(5)))
        #expect(offer.after[0].seconds == 390) // Four remaining rows; completed work takes no remaining time.
    }

    @Test func activeRestIsIncludedInRemainingBudget() {
        let work = exercise(sets: 1)
        let offer = ShorterSession.propose([work], protected: [work.id], budgetSeconds: 100,
                                          remainingRestSeconds: 90)
        #expect(offer.beforeSeconds == 120)
        #expect(offer.afterSeconds == 120)
        #expect(offer.status == .exceedsBudget)
    }

    @Test func oneSetPrescriptionIsNeverRaisedToTwo() {
        let work = exercise(sets: 1)
        let offer = ShorterSession.propose([work], protected: [work.id], budgetSeconds: 60)
        #expect(offer.after == [work])
    }

    @Test func omissionRequiresExplicitChoice() {
        let work = [exercise(sets: 1), exercise(sets: 1)]
        let keep = ShorterSession.propose(work, protected: [work[0].id], budgetSeconds: 30)
        #expect(keep.status == .exceedsBudget)
        let omit = ShorterSession.propose(work, protected: [work[0].id], budgetSeconds: 30, allowOmission: true)
        #expect(omit.status == .withinEstimate)
        #expect(omit.after[1].rows.isEmpty)
    }

    @Test func durationAndUnilateralWorkUseSharedEstimateWithoutShorteningRest() {
        let work = ShorterSession.ExerciseWork(
            id: UUID(), rows: (0..<3).map { _ in .init(id: UUID(), durationSeconds: 60) },
            restSeconds: 180, unilateral: true
        )
        #expect(work.seconds == 720)
        let offer = ShorterSession.propose([work], protected: [work.id], budgetSeconds: 420)
        #expect(offer.afterSeconds == 420)
        #expect(offer.after[0].restSeconds == 180)
        #expect(offer.after[0].rows.map(\.durationSeconds) == [60, 60])
    }
}
