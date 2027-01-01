import Domain
import Testing
@testable import TrendsPresentation

private struct PartialCycle: CycleSource {
    let events: [MenstrualEvent]
    func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] { events }
    func cycleReading(in range: ClosedRange<CalendarDay>) async throws -> CycleReading {
        CycleReading(events: events, isComplete: false)
    }
}

@Suite("Cycle log sheet")
@MainActor
struct CycleLogModelTests {
    @Test func partialReadsKeepObservedStartsForMissedLogEdits() async {
        let start = cycleDay(20)
        let source = PartialCycle(events: [
            MenstrualEvent(day: start, isCycleStart: true),
            MenstrualEvent(day: cycleDay(2), isCycleStart: true),
        ])
        let result = await MissedLogAnswer.starts(around: cycleToday, cycle: source, profile: nil)
        #expect(result?.isComplete == false)
        #expect(result?.days == [start, cycleDay(2)])
    }

    @Test func oneAnswerIsEnoughToSave() async {
        let store = CycleLogStore()
        let model = CycleLogModel(day: cycleToday, logs: store)
        await model.load()
        #expect(!model.canSave)

        model.setSeverity(2, of: .cramps)

        #expect(await model.save())
        #expect(await store.stored[cycleToday] == CycleDayLog(day: cycleToday, symptoms: CycleSymptoms(cramps: 2)))
        #expect(model.canDelete)
    }

    @Test func editingKeepsWhatOtherScreensWrote() async {
        var log = periodStart(0)
        log.longCycle = .realCycle
        log.sessionOption = .byEffort
        log.note = "first"
        let store = CycleLogStore([log])
        let model = CycleLogModel(day: cycleToday, logs: store)
        await model.load()
        #expect(model.isPeriodStart && model.flow == .medium && model.note == "first")

        model.flow = .spotting
        model.note = "  "
        model.setSign(.largeClots, isSelected: true)

        #expect(await model.save())
        let saved = await store.stored[cycleToday]
        #expect(saved?.flow == .spotting)
        #expect(saved?.isPeriodStart == false)
        #expect(saved?.note == nil)
        #expect(saved?.bleedingSigns == [.largeClots])
        #expect(saved?.longCycle == .realCycle)
        #expect(saved?.sessionOption == .byEffort)
    }

    @Test func deleteRemovesTheDayAndClearsTheDraft() async {
        let store = CycleLogStore([periodStart(0), periodStart(28)])
        let model = CycleLogModel(day: cycleToday, logs: store)
        await model.load()

        #expect(await model.delete())

        #expect(await store.stored.keys.sorted() == [cycleDay(28)])
        #expect(model.flow == nil && !model.isPeriodStart && !model.canDelete && !model.canSave)
    }

    @Test func deleteKeepsWhatOtherScreensWrote() async {
        var log = periodStart(0)
        log.longCycle = .realCycle
        log.sessionOption = .rest
        let store = CycleLogStore([log])
        let model = CycleLogModel(day: cycleToday, logs: store)
        await model.load()

        #expect(await model.delete())

        #expect(await store.stored[cycleToday]
            == CycleDayLog(day: cycleToday, longCycle: .realCycle, sessionOption: .rest))
        #expect(!model.canDelete)
    }

    @Test func deleteAllRemovesEveryDayIncludingOtherScreensAnswers() async {
        var log = periodStart(28)
        log.longCycle = .realCycle
        log.sessionOption = .rest
        let store = CycleLogStore([periodStart(0), log])
        let model = CycleLogModel(day: cycleToday, logs: store)
        await model.load()

        #expect(await model.deleteAll())

        #expect(await store.stored.isEmpty)
        #expect(model.flow == nil && !model.isPeriodStart && !model.canDelete && !model.canSave)
    }

    @Test func deleteAllIsOfferedOnAnEmptyDay() async {
        let store = CycleLogStore([periodStart(28)])
        let model = CycleLogModel(day: cycleToday, logs: store)
        #expect(!model.canDeleteAll)
        await model.load()

        #expect(model.canDeleteAll && !model.canDelete)
        #expect(await model.deleteAll())
        #expect(await store.stored.isEmpty)
    }

    @Test func failedDeleteAllKeepsTheLogsAndTheDraft() async {
        let store = CycleLogStore([periodStart(0), periodStart(28)])
        let model = CycleLogModel(day: cycleToday, logs: store)
        await model.load()
        await store.fail(writes: true)

        #expect(await model.deleteAll() == false)

        #expect(await store.stored.count == 2)
        #expect(model.errorMessage != nil && model.flow == .medium && model.isPeriodStart && model.canDelete)
    }

    @Test func takingBackTheOnlyAnswerCanBeSaved() async {
        let store = CycleLogStore([CycleDayLog(day: cycleToday, flow: .light)])
        let model = CycleLogModel(day: cycleToday, logs: store)
        await model.load()
        model.flow = nil

        #expect(await model.save())
        #expect(await store.stored.isEmpty)
        #expect(!model.canSave && !model.canDelete)
    }

    @Test func errorsKeepTheDraft() async {
        let store = CycleLogStore([periodStart(0)])
        let model = CycleLogModel(day: cycleToday, logs: store)
        await model.load()
        await store.fail(writes: true)
        model.flow = .heavy
        model.note = "kept"

        #expect(await model.save() == false)
        #expect(model.errorMessage != nil)
        #expect(await model.delete() == false)
        #expect(model.flow == .heavy && model.note == "kept" && model.isPeriodStart)
    }

    @Test func nothingIsSavedOverAnUnreadDay() async {
        let store = CycleLogStore([periodStart(0)])
        await store.fail(reads: true)
        let model = CycleLogModel(day: cycleToday, logs: store)
        await model.load()
        model.flow = .light

        #expect(model.errorMessage != nil)
        #expect(await model.save() == false)

        await store.fail()
        await model.load()
        #expect(model.flow == .medium && model.errorMessage == nil)
    }
}
