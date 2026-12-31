import Domain
import Fixtures
import Foundation
import Testing
@testable import TodayPresentation

@Suite("Today: the one pending prompt")
struct TodayPromptTests {
    private func facts(_ prompts: [TodayPrompt], shownByPrimary: TodayPrompt? = nil) -> TodayPrompt.Facts {
        var facts = TodayPrompt.Facts()
        for prompt in prompts {
            switch prompt {
            case .rotationOffer: facts.rotationOffer = true
            case .sourceFailure: facts.sourceFailure = true
            case .confirmBreak: facts.confirmBreak = true
            case .runPain: facts.runPain = true
            case .runEffort: facts.runEffort = true
            case .dogRun: facts.dogRun = true
            case .checkIn: facts.checkIn = true
            case .periodFlow: facts.periodFlow = true
            case .deloadFollowUp: facts.deloadFollowUp = true
            case .weekReplan: facts.weekReplan = true
            case .postMarathonReturn: facts.postMarathonReturn = true
            case .runOffer: facts.runOffer = true
            case .connectHealth: facts.connectHealth = true
            case .connectGarmin: facts.connectGarmin = true
            case .dogWalk: facts.dogWalk = true
            case .profileQuestion: facts.profileQuestion = true
            }
        }
        facts.shownByPrimary = shownByPrimary
        return facts
    }

    @Test("nothing applicable shows no prompt")
    func none() {
        #expect(TodayPrompt.next(.init()) == nil)
    }

    @Test("each prompt alone is the pending prompt")
    func alone() {
        for prompt in TodayPrompt.allCases {
            #expect(TodayPrompt.next(facts([prompt])) == prompt)
        }
    }

    @Test("for every pair the earlier prompt wins, in either input order")
    func everyPair() {
        let all = TodayPrompt.allCases
        for (index, first) in all.enumerated() {
            for second in all[(index + 1)...]
            where !(first == .sourceFailure && (second == .runPain || second == .runEffort)) {
                #expect(TodayPrompt.next(facts([first, second])) == first)
                #expect(TodayPrompt.next(facts([second, first])) == first)
            }
        }
    }

    @Test("the full priority order, from rotation offer to profile question")
    func order() {
        #expect(
            TodayPrompt.allCases
                == [.rotationOffer, .sourceFailure, .confirmBreak, .runPain, .runEffort, .dogRun, .periodFlow, .checkIn,
                    .deloadFollowUp, .weekReplan, .postMarathonReturn,
                    .runOffer,
                    .connectHealth, .connectGarmin, .dogWalk, .profileQuestion]
        )
        #expect(TodayPrompt.next(facts(TodayPrompt.allCases)) == .rotationOffer)
    }

    @Test("a rotation offer wins over a run pain report and the check-in")
    func rotationOfferFirst() {
        #expect(TodayPrompt.next(facts([.runPain, .rotationOffer, .checkIn])) == .rotationOffer)
    }

    @Test("a run pain report wins over the check-in, the run offer and the questions")
    func runPainBeforeTheRest() {
        #expect(TodayPrompt.next(facts([.checkIn, .runPain])) == .runPain)
        #expect(TodayPrompt.next(facts([.runOffer, .dogRun, .runPain])) == .runPain)
        #expect(TodayPrompt.next(facts([.sourceFailure, .checkIn])) == .sourceFailure)
    }

    @Test("a source failure and a break question wait while a run question is pending (#1089)")
    func runQuestionBeforeSourceFailure() {
        #expect(TodayPrompt.next(facts([.sourceFailure, .runPain])) == .runPain)
        #expect(TodayPrompt.next(facts([.sourceFailure, .confirmBreak, .runEffort])) == .runEffort)
        #expect(TodayPrompt.next(facts([.confirmBreak, .runEffort])) == .confirmBreak)
    }

    @Test("the check-in is asked before the soft run offer, which comes before connecting a source")
    func runOfferAfterCheckIn() {
        #expect(TodayPrompt.next(facts([.runOffer, .checkIn])) == .checkIn)
        #expect(TodayPrompt.next(facts([.connectHealth, .runOffer])) == .runOffer)
    }

    @Test("Reviewing the week waits for the check-in and wins over an optional run")
    func replanPriority() {
        #expect(TodayPrompt.next(facts([.weekReplan, .checkIn])) == .checkIn)
        #expect(TodayPrompt.next(facts([.weekReplan, .runOffer])) == .weekReplan)
        #expect(TodayPrompt.next(facts([.postMarathonReturn, .runOffer])) == .postMarathonReturn)
    }

    @Test("a prompt the primary action shows is not repeated; the next one takes its place")
    func notRepeated() {
        #expect(TodayPrompt.next(facts([.checkIn, .connectHealth], shownByPrimary: .checkIn)) == .connectHealth)
        #expect(TodayPrompt.next(facts([.checkIn], shownByPrimary: .checkIn)) == nil)
    }
}

@MainActor
@Suite("Today week re-planning")
struct TodayWeekReplanTests {
    @Test func racePreviewMatchesTheSharedScheduleAndKeepsEffortUncertainty() async throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let calendar = Calendar(identifier: .gregorian)
        let today = CalendarDay(now, calendar: calendar)
        func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }
        let intervals = PlannedRun(day: day(-5), purpose: .intervals, durationMinutes: 45)
        let race = PlannedRun(day: day(4), purpose: .race, distanceMeters: 10_000, racePriority: .primary)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000))
        goal.setRunningSchedule([intervals, PlannedRun(day: today, purpose: .easy), race])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [], profiles: store, workouts: store, calendar: calendar)
        await model.load(now: now)
        let preview = try #require(model.weekReplanPreview)
        #expect(preview.schedule.contains { $0.contains("Easy run") })
        #expect(preview.protectedSessions.contains { $0.contains("Race") })
        #expect(preview.effortNotes.contains { $0.contains("unknown") })
        #expect(preview.disclaimer != nil)
        #expect(preview.history.isEmpty)
    }

    @Test func aMissedKeyRunPromptsForReviewEvenWhenAnotherRunMustBePostponed() async throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let calendar = Calendar(identifier: .gregorian)
        let today = CalendarDay(now, calendar: calendar)
        let missed = PlannedRun(day: today.adding(days: -2, calendar: calendar), purpose: .tempo)
        let easy = PlannedRun(day: today, purpose: .easy)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000))
        goal.setRunningSchedule([missed, easy])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [], profiles: store, workouts: store, calendar: calendar)
        await model.load(now: now)
        #expect(model.weekReplanReason == "A key session was missed.")
        #expect(model.pendingPrompt == .weekReplan)
        #expect(model.visibleBlocks.contains(.pendingPrompt))

        model.dismissPendingPrompt()
        #expect(model.pendingPrompt == nil)
    }
}
