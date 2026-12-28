import AssistantPresentation
import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing

@MainActor
@Suite("Importing an AI answer")
struct PlanImportModelTests {
    private let bench = Exercise(name: "Bench Press (Barbell)", primaryMuscles: [.chest], equipment: .barbell)
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)

    private let answer = """
        Here you go:
        ```json
        {"format":"overreach.plan","version":1,
         "routines":[{"id":"full-a","name":"Full A","focus":"strength","exercises":["Squat (Barbell)","Bench Press (Barbell)"]}],
         "exerciseSettings":[{"exercise":"Squat (Barbell)","scheme":{"type":"linearLoad","sets":5,"reps":5,"targetRPE":8},
                              "incrementKg":2.5,"isMainLift":true}]}
        ```
        """

    private func makeModel() -> (PlanImportModel, TestStore) {
        let store = TestStore(exercises: [bench, squat])
        let model = PlanImportModel(
            exercises: store, routines: store, progression: store, format: Format(locale: Locale(identifier: "en_US"))
        )
        return (model, store)
    }

    @Test func previewsTheChangesBeforeSaving() async throws {
        let (model, store) = makeModel()
        await model.read(text: answer)

        let preview = try #require(model.preview)
        #expect(preview.canImport)
        #expect(preview.issues.isEmpty)
        #expect(preview.correction == nil)
        #expect(preview.routines.map(\.name) == ["Full A"])
        #expect(preview.routines.first?.detail == "Strength · Squat (Barbell), Bench Press (Barbell)")
        #expect(preview.settings.first?.detail == "5 × 5 @ RPE 8 · +2.5 kg · main lift")
        #expect(try await store.allRoutines().isEmpty)
    }

    @Test func confirmingSavesAndImportingAgainDoesNotDuplicate() async throws {
        let (model, store) = makeModel()
        await model.read(text: answer)
        #expect(await model.confirm())

        #expect(model.preview == nil)
        #expect(model.resultMessage == "Imported 1 routines and 1 exercise settings.")
        #expect(try await store.allRoutines().map(\.name) == ["Full A"])
        let settings = try await store.progressionSettings(for: squat.id)
        #expect(settings?.scheme == .linearLoad(sets: 5, reps: 5, targetRPE: 8))

        await model.read(text: answer)
        #expect(model.preview?.routines.first?.isUpdate == true)
        #expect(await model.confirm())
        #expect(try await store.allRoutines().count == 1)
    }

    @Test func updatingAnExistingRoutinePreservesRecordedTargets() async throws {
        let routine = Routine(name: "Full A", exerciseIDs: [squat.id])
        let target = RecordedExerciseTarget(
            sets: [.init(weightKg: 80, reps: 6, targetRPE: 7)], unavailableSetIndices: []
        )
        let entry = ExerciseEntry(exerciseID: squat.id, sets: [WorkoutSet(weightKg: 80, reps: 6)],
                                  recordedStrengthTarget: target)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let completed = StrengthSession(name: routine.name, startedAt: date, endedAt: date.addingTimeInterval(900),
                                        entries: [entry], routineID: routine.id)
        let store = TestStore(exercises: [bench, squat], sessions: [completed], routines: [routine])
        let model = PlanImportModel(
            exercises: store, routines: store, progression: store, format: Format(locale: Locale(identifier: "en_US"))
        )
        await model.read(text: answer)
        #expect(await store.sessions(from: .distantPast, to: .distantFuture) == [completed])
        #expect(await model.confirm())
        let updatedRoutine = try #require(try await store.allRoutines().first)
        #expect(updatedRoutine.id == routine.id && updatedRoutine.exerciseIDs == [squat.id, bench.id])
        #expect(await store.sessions(from: .distantPast, to: .distantFuture) == [completed])
    }

    @Test func problemsBlockTheImportAndComeWithACorrection() async throws {
        let (model, store) = makeModel()
        await model.read(text: answer.replacingOccurrences(of: "Bench Press (Barbell)\"]", with: "Press de banca\"]"))

        let preview = try #require(model.preview)
        #expect(!preview.canImport)
        #expect(preview.issues.first?.hasPrefix("Unknown exercise “Press de banca”") == true)
        #expect(preview.correction?.contains("\"Press de banca\" is not in the catalog") == true)
        #expect(await model.confirm() == false)
        #expect(try await store.allRoutines().isEmpty)
    }

    @Test func ignoredFieldsAreShownAndCanBeSentBack() async throws {
        let (model, _) = makeModel()
        await model.read(text: answer.replacingOccurrences(of: "\"name\":\"Full A\"", with: "\"name\":\"Full A\",\"day\":1"))

        let preview = try #require(model.preview)
        #expect(preview.canImport)
        #expect(preview.warnings == ["Ignored: routines[0].day. The app does not use this field."])
        #expect(preview.correction?.contains("routines[0].day is not part of the format") == true)
    }

    @Test func textWithoutAPlanSaysWhatToDo() async throws {
        let (model, _) = makeModel()
        await model.read(text: "Sounds good, let's do it!")
        #expect(model.preview?.issues == ["No plan found. Copy the reply format into the chat and ask again."])
    }

    @Test func clipboardInputUsesTheMessageReaderWithoutSaving() async throws {
        let (model, store) = makeModel()
        await model.readClipboard(answer)
        #expect(model.preview?.canImport == true)
        #expect(try await store.allRoutines().isEmpty)
        model.cancel()
        await model.readClipboard("   ")
        #expect(model.preview?.issues.first?.contains("No plan found") == true)
        model.cancel()
        await model.readClipboard("garbage")
        #expect(model.preview?.correction != nil)
    }

    @Test func shortcutTextDetectionRoutesOnlyPlanMessages() {
        #expect(PlanImportModel.isPlanText(answer))
        #expect(!PlanImportModel.isPlanText("ordinary copied text"))
    }

    @Test func cancellingDropsThePreview() async {
        let (model, _) = makeModel()
        await model.read(text: answer)
        model.isShowingPreview = false
        #expect(model.preview == nil)
        #expect(await model.confirm() == false)
    }

    @Test func unreadableFilesAreReported() async {
        let (model, _) = makeModel()
        await model.read(fileData: Data([0xFF, 0xFE, 0xFD]))
        #expect(model.errorMessage == "Could not open that file.")
        #expect(model.preview == nil)
    }

    @Test func opensPlanFilesThroughTheSamePreviewPath() async throws {
        let (model, store) = makeModel()
        let accepted = await model.read(fileData: Data(answer.utf8), filenameExtension: "overreach")
        #expect(accepted)
        #expect(model.preview?.canImport == true)
        #expect(try await store.allRoutines().isEmpty)
    }

    @Test(arguments: ["es", "gl"])
    func longLocalizedRepliesCanBePastedAndImportedFromFiles(_ language: String) async throws {
        let (pastedModel, pastedStore) = makeModel()
        let localizedLeadIn = language == "es" ? "Aquí tienes el plan. " : "Aquí tes o plan. "
        let longReply = String(repeating: localizedLeadIn, count: 20) + answer
        await pastedModel.read(pasted: [longReply])
        #expect(pastedModel.preview?.canImport == true)
        #expect(try await pastedStore.allRoutines().isEmpty)

        let (fileModel, fileStore) = makeModel()
        let accepted = await fileModel.read(fileData: Data(longReply.utf8), filenameExtension: "overreach")
        #expect(accepted)
        #expect(fileModel.preview?.canImport == true)
        #expect(try await fileStore.allRoutines().isEmpty)
    }

    @Test func detectsPlanJSONButDoesNotClaimOtherJSON() {
        let plan = "{\"format\":\"overreach.plan\",\"version\":1}"
        let context = "{\"format\":\"overreach.context\",\"version\":1}"
        let unrelated = "{\"name\":\"ordinary document\"}"
        #expect(PlanImportModel.isPlanDocument(plan, filenameExtension: "json"))
        #expect(PlanImportModel.isPlanDocument(context, filenameExtension: "txt"))
        #expect(!PlanImportModel.isPlanDocument(unrelated, filenameExtension: "json"))
        #expect(!PlanImportModel.isPlanDocument(plan, filenameExtension: "csv"))
    }

    @Test func rejectsEmptyAndOversizedPlanFiles() async {
        let (model, _) = makeModel()
        let emptyAccepted = await model.read(fileData: Data(), filenameExtension: "overreach")
        model.dismissError()
        let oversizedAccepted = await model.read(
            fileData: Data(repeating: 0, count: PlanImportModel.maximumFileBytes + 1), filenameExtension: "overreach"
        )
        #expect(!emptyAccepted)
        #expect(!oversizedAccepted)
        #expect(model.preview == nil)
    }
}
