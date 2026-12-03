import AssistantPresentation
import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing

@MainActor
@Suite("Importing a hybrid plan")
struct PlanImportHybridTests {
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let now = Date(timeIntervalSince1970: 1_795_089_600)  // 19 November 2026
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private let plan = """
        {"format": "overreach.plan", "version": 2, "mode": "extend", "startDate": "2026-11-23",
         "goal": {"kind": "hybrid", "priority": "strength",
                  "running": {"distanceMeters": 5000, "aimsForPainFree": true}},
         "runs": [{"id": "w1-sat", "week": 1, "weekday": "saturday", "purpose": "easy", "durationMinutes": 20}]}
        """

    private func model(_ store: TestStore, profiles: Bool = true) -> PlanImportModel {
        let fixedNow = now
        return PlanImportModel(
            exercises: store, routines: store, progression: store, profiles: profiles ? store : nil,
            clock: { fixedNow }, calendar: calendar, format: Format(locale: Locale(identifier: "en_US"))
        )
    }

    @Test func previewsAndSavesTheGoalAndRuns() async throws {
        let store = TestStore(exercises: [squat])
        let earlier = PlannedRun(day: CalendarDay(year: 2026, month: 11, day: 21), purpose: .easy, durationMinutes: 15)
        var goal = TrainingGoal(kind: .strength)
        goal.setRunningSchedule([earlier])
        try await store.save(AthleteProfile(goal: goal))
        let model = model(store)

        await model.read(text: plan)
        let preview = try #require(model.preview)
        #expect(preview.canImport)
        #expect(preview.extendsPlan)
        #expect(preview.goal?.title == "Hybrid (with running)")
        #expect(preview.goal?.detail == "Strength first · Run 5 km without pain")
        #expect(preview.goal?.isUpdate == true)
        // Every upcoming run after confirming: the earlier one stays, the plan's one is new.
        #expect(preview.runs.map(\.action) == [.keep, .add])
        #expect(preview.runs[1].day.contains("Nov 28"))
        #expect(preview.runs[1].detail == "Easy run · 20 min")
        #expect(preview.modeText
            == "Adds to your plan. Blocks and runs the answer does not mention stay as they are.")
        #expect(preview.summary == ["Runs: 1 new, 0 changed, 0 removed, 1 unchanged"])

        #expect(await model.confirm())
        #expect(model.resultMessage
            == "Imported 0 routines, 0 exercise settings, 0 blocks, 1 run changes and your goal.")
        let saved = try #require(try await store.profile().goal)
        #expect(saved.kind == .hybrid)
        #expect(saved.priority == .strength)
        #expect(saved.running == RunningGoal(distanceMeters: 5_000, aimsForPainFree: true))
        #expect(saved.scheduledRuns.map(\.day.description) == ["2026-11-21", "2026-11-28"])
    }

    @Test func needsTheProfileToSaveAGoal() async {
        let model = model(TestStore(exercises: [squat]), profiles: false)
        await model.read(text: plan)
        #expect(model.preview?.canImport == false)
    }
}
