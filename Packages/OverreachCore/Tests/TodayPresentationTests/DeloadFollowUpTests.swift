import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
@testable import TodayPresentation

@MainActor
@Suite("Today optional accepted-week feedback")
struct DeloadFollowUpTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 12, day: 10)
    private var now: Date { today.startDate(in: calendar).addingTimeInterval(12 * 3_600) }

    private func fixture(stress: Bool = false) async throws -> (TodayModel, TestStore) {
        let exercise = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
        let routine = Routine(name: "Legs", exerciseIDs: [exercise.id])
        let now = today.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let sessions = [2, 5, 9].map { daysAgo in
            StrengthSession(
                name: routine.name, startedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                endedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400 + 3_600),
                entries: [.init(exerciseID: exercise.id, sets: [.init(weightKg: 50, reps: 5)])], routineID: routine.id
            )
        }
        let store = TestStore(exercises: [exercise], sessions: sessions, routines: [routine])
        let start = today.adding(days: -8, calendar: calendar)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setStrengthSchedule([.init(day: today, routineID: routine.id)])
        try await store.save(AthleteProfile(goal: goal, deloads: [.init(
            start: start, days: 7, forLifeStress: stress ? true : nil, followUp: .init(acceptedOn: start)
        )]))
        let model = TodayModel(
            sources: [], profiles: store, workouts: store, exercises: store, routines: store,
            calendar: calendar, format: Format(locale: Locale(identifier: "en_US"))
        )
        await model.load(now: now)
        return (model, store)
    }

    @Test(arguments: [false, true]) func answerAndSkipPersistOnceWithoutChangingPlan(stress: Bool) async throws {
        for answer in DeloadFollowUp.Answer.allCases {
            let (model, store) = try await fixture(stress: stress)
            let card = try #require(model.deloadFollowUp)
            #expect(card.details.contains { $0.contains(stress ? "75 %" : "50 %") })
            #expect(card.details.contains { $0.contains("Missing effort stays unknown") })
            #expect(card.evidence == EvidenceLevel.heuristic.displayName)
            let before = await store.profile()
            #expect(await model.answerDeloadFollowUp(card, answer: answer, now: now))
            #expect(await model.answerDeloadFollowUp(card, answer: .fresher, now: now))
            await model.load(now: now)
            #expect(model.deloadFollowUp == nil)
            let after = await store.profile()
            #expect(after.deloads.count == 1)
            #expect(after.deloads[0].followUp?.answer == answer)
            #expect(after.goal == before.goal)
            #expect(after.deloadPostponedUntil == nil)
        }
    }

    @Test func failedSaveKeepsQuestionAndRetryWorks() async throws {
        let (model, store) = try await fixture()
        let card = try #require(model.deloadFollowUp)
        await store.setFailing(true)
        #expect(!(await model.answerDeloadFollowUp(card, answer: .skipped, now: now)))
        #expect(model.deloadFollowUp != nil)
        #expect(await store.profile().deloads[0].followUp?.answer == nil)
        await store.setFailing(false)
        #expect(await model.answerDeloadFollowUp(card, answer: .skipped, now: now))
        #expect(model.deloadFollowUp == nil)
    }

    @Test func restAndOngoingWorkoutSuppressFollowUpPrompt() async throws {
        let (model, store) = try await fixture()
        #expect(model.pendingPrompt(continuing: .resume("Legs")) != .deloadFollowUp)
        var profile = await store.profile()
        profile.logRest(on: today)
        try await store.save(profile)
        await model.load(now: now)
        #expect(model.pendingPrompt != .deloadFollowUp)
    }
}
