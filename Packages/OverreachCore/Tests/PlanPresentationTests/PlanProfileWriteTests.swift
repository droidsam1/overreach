import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

@MainActor
@Suite("Plan keeps profile changes made elsewhere")
struct PlanProfileWriteTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func model(_ profiles: InterleavingProfiles) async -> PlanModel {
        let store = TestStore()
        let fixedNow = now
        let model = PlanModel(profiles: profiles, workouts: store, exercises: store, progression: store,
                              clock: { fixedNow })
        await model.load()
        return model
    }

    @Test func staleCopyDoesNotOverwriteALaterWrite() async throws {
        let profiles = InterleavingProfiles(AthleteProfile(goal: TrainingGoal(kind: .hybrid)))
        let plan = await model(profiles)
        let lift = UUID()
        try await profiles.updateProfile {
            $0.weightUnit = .pounds
            $0.goal?.priorityLifts = [lift]
        }

        await plan.startBlock(focus: .strength, weeks: 4)
        await plan.setHasTargetDate(true)

        let stored = await profiles.profile()
        #expect(stored.weightUnit == .pounds)
        #expect(stored.goal?.priorityLifts == [lift])
        #expect(stored.goal?.targetDate != nil)
        #expect(stored.declaredBlocks.count == 1)
    }

    @Test func calendarChangeKeepsAWriteMadeBetweenItsReadAndSave() async throws {
        let run = PlannedRun(day: CalendarDay(now, calendar: .current), purpose: .easy)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([run])
        let profiles = InterleavingProfiles(AthleteProfile(goal: goal))
        let plan = await model(profiles)
        await profiles.writeAfterNextRead { $0.weightUnit = .pounds }

        #expect(await plan.removeRunningEntry(run.id))

        let stored = await profiles.profile()
        #expect(stored.weightUnit == .pounds)
        #expect(stored.goal?.scheduledRuns.isEmpty == true)
    }
}
