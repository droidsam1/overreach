@testable import AIExchange
import Domain
import Foundation
import Testing

@Suite("Routine variant plan contract")
struct RoutineVariantImportTests {
    private let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
    private let curl = Exercise(name: "Curl", primaryMuscles: [.biceps])
    private let day = CalendarDay(year: 2026, month: 12, day: 1)

    private func text(_ exercises: String, routine: String = "lower", reason: String = "deload") -> String {
        """
        {"format":"overreach.plan","version":2,"routines":[
          {"id":"lower","name":"Lower B","exercises":["Squat","Curl"]}],
         "blocks":[{"id":"base","weeks":3,"focus":"strength","routines":["lower"],
           "weekAdjustments":[{"week":1,"routineVariants":[{"routine":"\(routine)","reason":"\(reason)",
             "exercises":\(exercises)}]}]}]}
        """
    }

    private func plan(_ text: String, routines: [Routine] = [], profile: AthleteProfile? = nil) throws -> PlanImport {
        PlanImporter.plan(try PlanMessageReader.read(text).get(), exercises: [squat, curl], routines: routines,
                          settings: [:], profile: profile, today: day)
    }

    @Test func importsAndReimportsStableIDsAndExportsNamedTargets() throws {
        let overrides = #"[{"exercise":"Squat","workingSets":2,"reps":4,"targetRPE":6},"#
            + #"{"exercise":"Curl","omitted":true}]"#
        let text = text(overrides,
                        reason: "returnAfterDeload")
        let first = try plan(text)
        #expect(first.canImport)
        let routine = try #require(first.routines.first?.routine)
        let block = try #require(first.blocks.first)
        let variant = try #require(block.weekAdjustments.first?.routineVariants?.first)
        #expect(variant.routineID == routine.id && variant.reason == .returnAfterDeload)
        #expect(variant.exercises.first?.exerciseID == squat.id)
        var profile = AthleteProfile()
        profile.declaredBlocks = first.applying(to: [])
        let again = try plan(text, routines: [routine], profile: profile)
        #expect(again.canImport)
        #expect(again.applying(to: profile.declaredBlocks) == profile.declaredBlocks)
        let pack = ContextPackBuilder.build(.init(exercises: [squat, curl], routines: [routine], profile: profile),
                                            period: day...day, now: day.startDate())
        let snapshot = try ContextPlanSnapshot.make(pack, today: day, calendar: .current)
        let restoredWeek = try #require(snapshot.profile?.declaredBlocks.first?.weekAdjustments.first)
        let restored = try #require(restoredWeek.routineVariants?.first)
        #expect(restored.reason == variant.reason)
        #expect(restored.exercises.map(\.workingSets) == [2, nil])
        let prompt = PlanImporter.revisionPrompt(note: "Keep the return week", outcome: first.outcome(
            over: nil, today: day, calendar: .current), routineNames: [routine.id: routine.name],
            exerciseNames: [squat.id: squat.name, curl.id: curl.name], extendsPlan: false)
        #expect(prompt.contains("returnAfterDeload") && prompt.contains("Squat") && prompt.contains("omitted"))
    }

    @Test(arguments: [
        #"[{"exercise":"Unknown","workingSets":2}]"#,
        #"[{"exercise":"Squat","workingSets":0}]"#,
        #"[{"exercise":"Squat","reps":101}]"#,
        #"[{"exercise":"Squat","targetRPE":11}]"#,
        #"[{"exercise":"Squat","omitted":true,"workingSets":2}]"#,
        #"[{"exercise":"Squat","reps":4},{"exercise":"Squat","reps":5}]"#,
        #"[{"exercise":"Squat","omitted":true},{"exercise":"Curl","omitted":true}]"#,
        #"[{"exercise":"Squat","omitted":false}]"#,
        "[]",
    ])
    func rejectsInvalidOverrides(exercises: String) throws {
        #expect(try !plan(text(exercises)).canImport)
    }

    @Test func validatesReferencesReasonsAndDuplicateVariants() throws {
        let valid = #"[{"exercise":"Squat","workingSets":2}]"#
        #expect(try !plan(text(valid, routine: "missing")).canImport)
        #expect(try !plan(text(valid, reason: "vacation")).canImport)
        let message = try PlanMessageReader.read(text(valid)).get()
        var duplicate = message
        let variant = try #require(duplicate.blocks?[0].weekAdjustments?[0].routineVariants?.first)
        duplicate.blocks?[0].weekAdjustments?[0].routineVariants = [variant, variant]
        let rejected = PlanImporter.plan(duplicate, exercises: [squat, curl], routines: [], settings: [:], today: day)
        #expect(!rejected.canImport)
    }

    @Test func unknownNestedFieldsAreReportedAndTimedRepTargetsAreRejected() throws {
        let message = try PlanMessageReader.read(text(#"[{"exercise":"Squat","workingSets":2,"weightKg":100}]"#)).get()
        #expect(message.ignoredFields.contains { $0.hasSuffix("weightKg") })
        let hold = Exercise(name: "Squat", primaryMuscles: [.core], progressionProfile: .isometric)
        let parsed = try PlanMessageReader.read(text(#"[{"exercise":"Squat","reps":4}]"#)).get()
        let planned = PlanImporter.plan(parsed, exercises: [hold, curl], routines: [], settings: [:], today: day)
        #expect(!planned.canImport)
    }
}
