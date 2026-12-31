import Analytics
import Domain
import Foundation
import Testing

@Suite("Matched muscle blocks")
struct MuscleBlockComparisonTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }

    private func week(_ offset: Int) -> Date {
        let start = Date(timeIntervalSince1970: 1_767_571_200) // Monday, January 5, 2026
        return start.addingTimeInterval(Double(offset) * 7 * 86400)
    }

    private let press = Exercise(name: "Press", primaryMuscles: [.chest], secondaryMuscles: [.triceps])
    private let other = Exercise(name: "Other", primaryMuscles: [.triceps], secondaryMuscles: [.chest])

    private func block(_ offset: Int, covered: Bool = true, context: String = "rack A") -> MuscleBlockComparison.Block {
        .init(start: week(offset), weeks: 2, coveredWeeks: covered ? [week(offset), week(offset + 1)] : [],
              context: context, plannedSessions: 2, runningKilometres: offset == 0 ? 10 : 30)
    }

    private func session(_ offset: Int, reps: Int, extra: Int = 0, effort: Double = 8) -> StrengthSession {
        let date = week(offset).addingTimeInterval(3600)
        let sets = [WorkoutSet(weightKg: 80, reps: reps, rpe: effort),
                    WorkoutSet(kind: .warmup, weightKg: 40, reps: 10)]
        return StrengthSession(name: "Fixture", startedAt: date, endedAt: date.addingTimeInterval(60),
                               entries: [.init(exerciseID: press.id, sets: sets),
                                         .init(exerciseID: other.id,
                                               sets: Array(repeating: WorkoutSet(rpe: 5), count: extra))])
    }

    private func evaluate(
        _ sessions: [StrengthSession], first: MuscleBlockComparison.Block? = nil,
        second: MuscleBlockComparison.Block? = nil, anchor: UUID? = nil
    ) -> MuscleBlockComparison.Outcome {
        MuscleBlockComparison.evaluate(
            first ?? block(0), second ?? block(2),
            query: .init(
                muscle: .chest, anchor: anchor ?? press.id, match: .init(loadKg: 80, effort: 7.5...8.5),
                sessions: sessions, exercises: [press.id: press, other.id: other], now: week(4), calendar: calendar
            )
        )
    }

    @Test func comparesEqualExposureAndSeparatesWorkingFromEffectiveSets() {
        let sessions = [session(0, reps: 8), session(1, reps: 10),
                        session(2, reps: 9, extra: 4), session(3, reps: 9, extra: 4)]
        guard case let .compared(first, second) = evaluate(sessions) else {
            Issue.record("Expected comparable blocks")
            return
        }
        #expect(first.weeklyFractionalSets == 1)
        #expect(second.weeklyFractionalSets == 3)
        #expect(second.weeklyEffectiveSets == 1)
        #expect(second.directWorkingSets == 2 && second.effortQualifiedSets == 2)
        #expect(first.medianReps == 9 && second.medianReps == 9)
        #expect(first.repRange == 8...10 && second.sampleCount == 2)
        #expect(second.runningKilometres == 30)
    }

    @Test func fallingOutputWithMoreRunningRemainsDescriptive() {
        let sessions = [session(0, reps: 10), session(1, reps: 10),
                        session(2, reps: 7, extra: 2), session(3, reps: 8, extra: 2)]
        guard case let .compared(first, second) = evaluate(sessions) else {
            Issue.record("Expected comparable blocks")
            return
        }
        #expect(first.medianReps == 10 && second.medianReps == 7.5)
        #expect(second.runningKilometres != first.runningKilometres)
    }

    @Test func rejectsChangedLift() {
        var changed = session(3, reps: 8)
        changed.entries[0].exerciseID = other.id
        if case .unavailable(.insufficientPerformance) = evaluate([
            session(0, reps: 8), session(1, reps: 8), session(2, reps: 8), changed
        ]) {} else { Issue.record("Expected changed lift to lack matched observations") }
    }

    @Test func rejectsMissingWeeksChangedAnchorContextAndEffort() {
        let sessions = [session(0, reps: 8), session(1, reps: 8),
                        session(2, reps: 8), session(3, reps: 8, effort: 6)]
        if case .unavailable(.incompleteCoverage) = evaluate(sessions, second: block(2, covered: false)) {
        } else { Issue.record("Expected incomplete coverage") }
        if case .unavailable(.changedContext) = evaluate(sessions, second: block(2, context: "rack B")) {
        } else { Issue.record("Expected changed context") }
        if case .unavailable(.invalidTarget) = evaluate(sessions, anchor: UUID()) {
        } else { Issue.record("Expected unknown anchor") }
        if case .unavailable(.insufficientPerformance) = evaluate(sessions) {
        } else { Issue.record("Expected insufficient matched effort") }
        if case .unavailable(.invalidPeriod) = evaluate(sessions, second: block(1)) {
        } else { Issue.record("Expected overlapping blocks rejected") }
    }
    @Test func rejectsDuplicateSessionIDsAcrossBlocks() {
        let first = session(0, reps: 8)
        let later = session(2, reps: 10)
        let duplicate = StrengthSession(
            id: first.id, name: later.name, startedAt: later.startedAt,
            endedAt: later.endedAt, entries: later.entries
        )
        let result = evaluate([first, session(1, reps: 8), duplicate, session(3, reps: 10)])
        if case .unavailable(.ambiguousMapping) = result {} else {
            Issue.record("Expected duplicate IDs to make the comparison ambiguous")
        }
    }
}
