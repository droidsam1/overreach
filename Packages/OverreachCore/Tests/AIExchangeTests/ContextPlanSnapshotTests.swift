import AIExchange
import Domain
import Foundation
import Testing

struct ContextPlanSnapshotTests {
    @Test func sharedNamesAndStableRoutineIDsGiveTheSameImportDecisionAsTheApp() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let day = CalendarDay(year: 2027, month: 1, day: 4)
        let exercise = Exercise(id: UUID.stable("test-press"), name: "Synthetic Press", primaryMuscles: [.chest])
        let routine = Routine(
            id: UUID.stable("test-routine"), name: "Synthetic Routine", exerciseIDs: [exercise.id], kind: .skill,
            skillGoal: SkillGoal(measure: .reps, exerciseID: exercise.id, target: 8)
        )
        let input = ContextInput(exercises: [exercise], routines: [routine])
        let context = ContextPackBuilder.build(input, period: day...day, now: day.startDate(in: calendar),
                                               calendar: calendar)
        let pack = try ContextMessage.decode(ContextMessage.json(context))
        let snapshot = try ContextPlanSnapshot.make(pack, today: day, calendar: calendar)
        #expect(snapshot.availability.isEmpty)
        let availability: [CalendarDay: PlanEvaluationSnapshot.Availability] = [
            day: .init(strengthSlots: 1, runSlots: 0)
        ]
        let constrained = try ContextPlanSnapshot.make(pack, today: day, calendar: calendar, availability: availability)
        #expect(constrained.availability == availability)
        #expect(snapshot.routines.map(\.id) == [routine.id])
        #expect(snapshot.routines.first?.skillGoal?.measure == .reps)
        #expect(snapshot.routines.first?.skillGoal?.target == 8)
        #expect(snapshot.routines.first?.skillGoal?.exerciseID == snapshot.routines.first?.exerciseIDs.first)

        for name in [exercise.name, "Unknown"] {
            let text = """
                {"format":"overreach.plan","version":2,
                 "exerciseSettings":[{"exercise":"\(name)","incrementKg":2}],
                 "blocks":[{"id":"base","weeks":2,"focus":"strength","routines":["\(routine.id)"]}]}
                """
            let message = try PlanMessageReader.read(text).get()
            let preview = PlanImporter.plan(message, exercises: [exercise], routines: [routine], settings: [:],
                                            today: day, calendar: calendar)
            let evaluation = PlanImporter.evaluate(text, snapshot: snapshot)
            #expect(evaluation.canImport == preview.canImport)
            #expect(evaluation.canImport == (name == exercise.name))
        }
    }
}
