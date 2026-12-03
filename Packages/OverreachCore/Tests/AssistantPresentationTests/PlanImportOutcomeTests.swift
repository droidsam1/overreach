import AssistantPresentation
import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing

/// The preview shows the whole plan after confirming, marks what is new, changed, removed or unchanged, and gives a
/// request for the AI to send the whole plan again when it is not what the athlete expected (ADR-0054).
@MainActor
@Suite("The plan an import leaves")
struct PlanImportOutcomeTests {
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let now = Date(timeIntervalSince1970: 1_795_089_600)  // 19 November 2026
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private func plan(mode: String, sessions: String) -> String {
        """
        {"format": "overreach.plan", "version": 2, "mode": "\(mode)", "startDate": "2026-11-23",
         "goal": {"kind": "hybrid"},
         "blocks": [{"id": "base", "name": "Base", "focus": "strength", "weeks": 2, "sessionsPerWeek": 2,
                     "runSessions": [\(sessions)]}]}
        """
    }

    private let easy = #"{"id": "easy", "purpose": "easy", "durationMinutes": 20, "preferredDays": ["tuesday"]}"#
    private let long = #"{"id": "long", "purpose": "long", "distanceMeters": 3000, "preferredDays": ["saturday"]}"#

    private func model(_ store: TestStore) -> PlanImportModel {
        let fixedNow = now
        return PlanImportModel(
            exercises: store, routines: store, progression: store, profiles: store,
            clock: { fixedNow }, calendar: calendar, format: Format(locale: Locale(identifier: "en_US"))
        )
    }

    /// A store with the two-session plan already confirmed.
    private func planned() async throws -> TestStore {
        let store = TestStore(exercises: [squat])
        try await store.save(AthleteProfile())
        let model = model(store)
        await model.read(text: plan(mode: "replace", sessions: "\(easy), \(long)"))
        #expect(await model.confirm())
        return store
    }

    @Test func theSameAnswerAgainShowsNoChanges() async throws {
        let model = model(try await planned())
        await model.read(text: plan(mode: "extend", sessions: "\(easy), \(long)"))
        let preview = try #require(model.preview)
        #expect(preview.summary == ["No changes to your blocks or runs."])
        #expect(preview.blocks.map(\.action) == [.keep])
        #expect(preview.runs.allSatisfy { $0.action == .keep })
    }

    @Test func droppedRunsAreShownAsRemovedInTheFinalPlan() async throws {
        let model = model(try await planned())
        await model.read(text: plan(mode: "extend", sessions: easy))
        let preview = try #require(model.preview)
        #expect(preview.blocks.map(\.action) == [.update])
        #expect(preview.runs.map(\.action) == [.keep, .remove, .keep, .remove])
        #expect(preview.summary == ["Blocks: 0 new, 1 changed, 0 removed, 0 unchanged",
                                    "Runs: 0 new, 0 changed, 2 removed, 2 unchanged"])
    }

    @Test func aReplacedBlockIsListedAsRemoved() async throws {
        let model = model(try await planned())
        let other = """
            {"format": "overreach.plan", "version": 2, "startDate": "2026-11-23",
             "blocks": [{"id": "next", "name": "Next", "focus": "hypertrophy", "weeks": 3, "sessionsPerWeek": 3}]}
            """
        await model.read(text: other)
        let preview = try #require(model.preview)
        #expect(preview.blocks.map(\.name) == ["Next", "Base"])
        #expect(preview.blocks.map(\.action) == [.add, .remove])
    }

    @Test func theRevisionRequestCarriesTheNoteThePlanAndWhatGoes() async throws {
        let model = model(try await planned())
        await model.read(text: plan(mode: "extend", sessions: easy))
        let prompt = try #require(model.revisionPrompt(note: "Keep the Saturday long run."))
        #expect(prompt.contains("What I want: Keep the Saturday long run."))
        #expect(prompt.contains(#""mode": "extend""#))
        #expect(prompt.contains(#""id" : "base""#))
        #expect(prompt.contains("- run 2026-11-28 long 3000 m"))
        #expect(prompt.contains(#"with "mode": "replace""#))
    }
}
