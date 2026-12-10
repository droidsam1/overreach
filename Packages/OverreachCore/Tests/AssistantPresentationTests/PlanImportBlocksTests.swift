import AssistantPresentation
import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing

@MainActor
@Suite("Importing a plan with blocks")
struct PlanImportBlocksTests {
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let now = Date(timeIntervalSince1970: 1_795_089_600)  // 19 November 2026
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private let plan = """
        {"format": "overreach.plan", "version": 1, "startDate": "2027-01-04",
         "routines": [{"id": "lower", "name": "Lower", "exercises": ["Squat (Barbell)"],
                       "prescriptions": [{"exercise": "Squat (Barbell)",
                                          "scheme": {"type": "linearLoad", "sets": 5, "reps": 5}}]}],
         "blocks": [{"name": "Strength", "focus": "strength", "weeks": 6, "routines": ["lower"]},
                    {"focus": "hypertrophy", "weeks": 4, "routines": ["lower"]}]}
        """

    private func model(_ store: TestStore, profiles: Bool = true) -> PlanImportModel {
        let fixedNow = now
        return PlanImportModel(
            exercises: store, routines: store, progression: store, profiles: profiles ? store : nil,
            clock: { fixedNow }, calendar: calendar, format: Format(locale: Locale(identifier: "en_US"))
        )
    }

    @Test func previewsAndSavesTheBlocks() async throws {
        let store = TestStore(exercises: [squat])
        var profile = AthleteProfile()
        let september = CalendarDay(year: 2026, month: 9, day: 1)
        let earlier = TrainingBlock(focus: .hypertrophy, start: september, isDeclared: true)
        profile.declaredBlocks = [earlier]
        try await store.save(profile)
        let model = model(store)

        await model.read(text: plan)
        let preview = try #require(model.preview)
        #expect(preview.canImport)
        // The whole plan after confirming: the earlier block stays, the plan's two are new.
        #expect(preview.blocks.map(\.name) == ["Hypertrophy", "Strength", "Hypertrophy"])
        #expect(preview.blocks.map(\.action) == [.keep, .add, .add])
        #expect(preview.blocks[0].detail == "From Sep 1, 2026")
        #expect(preview.blocks[1].detail == "Strength · 6 weeks from Jan 4, 2027 · 1 session per week · Lower")
        #expect(preview.blocks[2].detail == "4 weeks from Feb 15, 2027 · 1 session per week · Lower")
        #expect(preview.modeText == "Replaces your plan from Jan 4, 2027: from that day on, it is the plan below.")
        #expect(preview.summary == ["Blocks: 2 new, 0 changed, 0 removed, 1 unchanged"])

        #expect(await model.confirm())
        #expect(model.resultMessage == "Imported 1 routines, 0 exercise settings and a plan of 2 blocks.")
        let saved = try await store.profile().declaredBlocks
        #expect(saved.count == 3)
        #expect(saved.first == earlier)
        let routine = try #require(try await store.allRoutines().first)
        #expect(saved[1].routineIDs == [routine.id])
        #expect(routine.prescription(for: squat.id) == .linearLoad(sets: 5, reps: 5, targetRPE: 8))
    }

    @Test func previewsStrengthWindowsAndKeepsConfirmedDatesAcrossRevisions() async throws {
        let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
        let store = TestStore(exercises: [squat], routines: [routine])
        let booked = PlannedStrength(day: .init(year: 2027, month: 1, day: 5), routineID: routine.id)
        var profile = AthleteProfile(goal: TrainingGoal(kind: .hybrid))
        profile.goal?.setStrengthSchedule([booked])
        try await store.save(profile)
        let model = model(store)
        let reply = """
            {"format":"overreach.plan","version":2,"mode":"extend","startDate":"2027-01-04",
             "blocks":[{"id":"base","focus":"strength","weeks":4,"routines":["Lower"],
               "strengthWindows":[{"routine":"Lower","occurrence":1,"startDay":3,"endDay":5}]}]}
            """

        await model.read(text: reply)
        #expect(model.preview?.blocks.first?.detail.contains("Lower, session 1, days 4–6 of each block week") == true)
        #expect(try await store.profile().declaredBlocks.isEmpty)
        #expect(await model.confirm())
        let initial = try await store.profile()
        #expect(initial.declaredBlocks.first?.strengthWindows?.first?.startDay == 3)
        #expect(initial.goal?.scheduledStrength == [booked])

        await model.read(text: reply)
        #expect(await model.confirm())
        #expect(try await store.profile().declaredBlocks == initial.declaredBlocks)

        await model.read(text: reply.replacingOccurrences(of: "\"startDay\":3", with: "\"startDay\":4"))
        #expect(await model.confirm())
        let revised = try await store.profile()
        #expect(revised.declaredBlocks.count == 1)
        #expect(revised.declaredBlocks.first?.strengthWindows?.first?.startDay == 4)
        #expect(revised.goal?.scheduledStrength == [booked])
    }

    @Test func blocksNeedSomewhereToBeSaved() async {
        let model = model(TestStore(exercises: [squat]), profiles: false)
        await model.read(text: plan)
        #expect(model.preview?.canImport == false)
        #expect(await model.confirm() == false)
    }
}
