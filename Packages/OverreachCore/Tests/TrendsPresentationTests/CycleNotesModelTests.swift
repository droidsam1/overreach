import Domain
import Foundation
import Testing
@testable import TrendsPresentation

@Suite("Cycle screen notes and missed logs")
@MainActor
struct CycleNotesModelTests {
    /// Starts 28 and 28 days apart, then a 60-day gap.
    private let logs = [periodStart(126), periodStart(98), periodStart(70), periodStart(10)]

    private func model(_ store: CycleLogStore, profile: AthleteProfile = cycleProfile()) -> CycleModel {
        CycleModel(
            cycle: LoggedCycleSource(health: nil, logs: store), logs: store,
            profiles: CycleProfileStore(stored: profile), calendar: cycleCalendar,
            locale: Locale(identifier: "en_US"), now: { cycleToday.startDate(in: cycleCalendar) }
        )
    }

    private func screen(_ model: CycleModel) async throws -> CycleModel.Screen {
        await model.load()
        guard case .ready(let screen) = model.state else { throw CycleTestFailure() }
        return screen
    }

    @Test(arguments: [LongCycleAnswer.realCycle, .missedLog])
    func theAnswerIsStoredOnTheClosingStart(answer: LongCycleAnswer) async throws {
        let store = CycleLogStore(logs)
        let model = model(store)
        let before = try await screen(model)
        let question = try #require(before.missedLogQuestions.first)
        #expect(question.id == cycleDay(10))

        await model.answer(answer, to: question)

        #expect(await store.stored[cycleDay(10)]?.longCycle == answer)
        #expect(await store.stored[cycleDay(10)]?.flow == .medium)
        guard case .ready(let after) = model.state else { throw CycleTestFailure() }
        #expect(after.missedLogQuestions.isEmpty)
        // Only a real cycle counts towards the estimate.
        #expect((after.nextPeriod != before.nextPeriod) == (answer == .realCycle))
    }

    @Test func noQuestionOutsideANaturalCycle() async throws {
        let model = model(CycleLogStore(logs), profile: cycleProfile(.hormonalContraception))
        #expect(try await screen(model).missedLogQuestions.isEmpty)
    }

    @Test func aPeriodAddedInsideTakesBackTheMissedAnswer() async {
        var closing = periodStart(10)
        closing.longCycle = .missedLog
        let store = CycleLogStore([periodStart(70), closing])
        let log = CycleLogModel(day: cycleDay(40), logs: store)
        await log.load()
        log.flow = .medium
        log.isPeriodStart = true

        #expect(await log.save())

        #expect(await store.stored[cycleDay(10)]?.longCycle == nil)
    }

    /// Periods from Apple Health leave only the answer in the log, on the start that closes the long cycle.
    @Test func aPeriodAddedInsideTakesBackTheAnswerOnAStartFromHealth() async throws {
        let closing = CycleDayLog(day: cycleDay(10), longCycle: .missedLog)
        let store = CycleLogStore([closing])
        let health = HealthPeriods(events: [70, 10].map {
            MenstrualEvent(day: cycleDay($0), flow: .medium, isCycleStart: true)
        })
        let model = CycleModel(
            cycle: LoggedCycleSource(health: health, logs: store), logs: store,
            profiles: CycleProfileStore(stored: cycleProfile()), calendar: cycleCalendar,
            locale: Locale(identifier: "en_US"), now: { cycleToday.startDate(in: cycleCalendar) }
        )
        let log = try #require(model.calendarModel().logModel(for: cycleDay(40)))
        await log.load()
        log.flow = .medium
        log.isPeriodStart = true

        #expect(await log.save())

        // The log held only the answer.
        #expect(await store.stored[cycleDay(10)] == nil)
    }

    @Test func theIronNoteFollowsTwoHeavyDays() async throws {
        var first = periodStart(3)
        first.flow = .heavy
        let heavy = CycleDayLog(day: cycleDay(2), flow: .heavy)
        let notes = try await screen(model(CycleLogStore([first, heavy]))).practicalNotes
        #expect(notes.map(\.text).first?.hasPrefix("Heavy bleeding is linked to low iron.") == true)
        #expect(try await screen(model(CycleLogStore([first]))).practicalNotes.isEmpty)
    }
}
