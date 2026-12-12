import Domain
import Fixtures
import Foundation
import Testing
import TodayPresentation

@MainActor
struct MaintenanceTodayTests {
    @Test func maintenanceNeverOverridesIllnessOrWarningSignsAndEndsOnChosenDate() async throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let today = CalendarDay(now)
        let exerciseID = UUID()
        let routineID = UUID()
        let store = TestStore()
        let checkIns = CheckInStore([CheckIn(day: today, isSick: true, exerciseWarningSigns: true)])
        let model = TodayModel(sources: [], checkIns: checkIns, profiles: store)
        await model.load(now: now)
        let original = model.readiness
        let symptomAdvice = model.symptomAdvice
        #expect(model.nextAction == .rest)
        var profile = AthleteProfile()
        profile.strengthMaintenance = StrengthMaintenanceIntent(
            start: today, end: today, review: today, priority: .running,
            exerciseIDs: [exerciseID], muscleGroups: [.chest], doses: [
                StrengthMaintenanceDose(routineID: routineID, exerciseID: exerciseID, originalSets: 4, sets: 2),
            ]
        )
        try await store.save(profile)
        await model.load(now: now)
        #expect(model.readiness == original)
        #expect(model.nextAction == .rest)
        #expect(model.symptomAdvice == symptomAdvice)
        #expect(model.maintenanceContext?.contains("Running priority") == true)
        #expect(model.maintenanceContext?.contains("Review") == true)
        await model.load(now: now.addingTimeInterval(86_400))
        #expect(model.maintenanceContext == nil)
    }
}
