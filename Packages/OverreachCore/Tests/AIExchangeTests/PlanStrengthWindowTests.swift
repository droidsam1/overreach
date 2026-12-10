@testable import AIExchange
import Domain
import Foundation
import Testing

@Suite("Strength windows in plan replies")
struct PlanStrengthWindowTests {
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let today = CalendarDay(year: 2027, month: 1, day: 4)
    private let valid = #"{"routine":"Lower","occurrence":1,"startDay":3,"endDay":5}"#

    private func importPlan(_ windows: String? = nil, version: Int = 2) throws -> PlanImport {
        let field = windows.map { #","strengthWindows":[\#($0)]"# } ?? ""
        let text = """
            {"format":"overreach.plan","version":\(version),"startDate":"2027-01-04",
             "routines":[{"name":"Lower","exercises":["Squat (Barbell)"]},
                         {"name":"Extra","exercises":["Squat (Barbell)"]}],
             "blocks":[{"id":"base","focus":"strength","weeks":2,"routines":["Lower"]\(field)}]}
            """
        let message = try PlanMessageReader.read(text).get()
        return PlanImporter.plan(message, exercises: [squat], routines: [], settings: [:], today: today)
    }

    @Test(arguments: [1, 2]) func legacyRepliesHaveNoWindows(version: Int) throws {
        let planned = try importPlan(version: version)
        #expect(planned.canImport)
        #expect(planned.blocks.first?.strengthWindows == nil)
    }

    @Test(arguments: [
        #"{"routine":"Lower","occurrence":1,"startDay":3,"endDay":5}"#, "true",
    ]) func aVersionOneReplyStillIgnoresWindows(window: String) throws {
        let planned = try importPlan(window, version: 1)
        #expect(planned.canImport)
        #expect(planned.blocks.first?.strengthWindows == nil)
        #expect(planned.warnings.contains(.ignoredField("blocks[0].strengthWindows")))
    }

    @Test(arguments: [
        (#""startDay":3"#, #""startDay":-1"#, "startDay"),
        (#""endDay":5"#, #""endDay":7"#, "endDay"),
        (#""endDay":5"#, #""endDay":2"#, "endDay"),
        (#""occurrence":1"#, #""occurrence":2"#, "occurrence"),
        (#""occurrence":1"#, #""occurrence":1,"week":3"#, "week"),
        (#""routine":"Lower""#, #""routine":"Extra""#, "routine"),
        (#""routine":"Lower""#, #""routine":"Unknown""#, "routine"),
    ]) func rejectsInvalidWindows(original: String, replacement: String, key: String) throws {
        let planned = try importPlan(valid.replacingOccurrences(of: original, with: replacement))
        #expect(!planned.canImport)
        #expect(planned.issues.contains { issue in
            guard case let .invalidValue(field, _, _) = issue else { return false }
            return field == "blocks[0].strengthWindows[0].\(key)"
        })
    }

    @Test func duplicateScopesAreRejected() throws {
        #expect(try !importPlan(valid + "," + valid).canImport)
    }

    @Test func contextAndStoredBlocksRoundTripTheWindows() throws {
        let planned = try importPlan(valid)
        let block = try #require(planned.blocks.first)
        let routine = try #require(planned.routines.first?.routine)
        let data = try JSONEncoder().encode(block)
        #expect(try JSONDecoder().decode(TrainingBlock.self, from: data) == block)

        let profile = AthleteProfile(declaredBlocks: [block])
        let pack = ContextPackBuilder.build(
            ContextInput(exercises: [squat], routines: [routine], profile: profile),
            period: today...today, now: today.startDate()
        )
        let exported = try #require(pack.athlete.declaredBlocks.first?.strengthWindows?.first)
        #expect(exported.routine == routine.id.uuidString)
        #expect(exported.startDay == 3)
        #expect(exported.endDay == 5)
        #expect(pack.imports?.first?.schema == PlanMessage.schemaURL)

        let windowJSON = try #require(String(data: JSONEncoder().encode(exported), encoding: .utf8))
        let revision = """
            {"format":"overreach.plan","version":2,"mode":"extend",
             "blocks":[{"id":"base","focus":"strength","weeks":2,"routines":["Lower"],
                        "strengthWindows":[\(windowJSON)]}]}
            """
        let message = try PlanMessageReader.read(revision).get()
        let updated = PlanImporter.plan(message, exercises: [squat], routines: [routine], settings: [:],
                                        profile: profile, today: today)
        #expect(updated.canImport)
        #expect(updated.applying(to: [block]) == [block])
    }
}
