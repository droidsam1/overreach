import AssistantPresentation
import Domain
import Fixtures
import Foundation
import Testing

private actor PlanJournal: DiagnosticSink {
    private(set) var events: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) async { events.append(event) }
}

@MainActor
private final class PausingPlanJournal: DiagnosticSink {
    var events: [DiagnosticEvent] = []
    var pause: CheckedContinuation<Void, Never>?

    func record(_ event: DiagnosticEvent) async {
        events.append(event)
        if events.count == 1 { await withCheckedContinuation { pause = $0 } }
    }
}

private actor FailingPlanRoutines: RoutineRepository {
    let store: TestStore
    var failRead = false
    var failSave = false
    init(_ store: TestStore) { self.store = store }
    func configure(read: Bool = false, save: Bool = false) { failRead = read; failSave = save }
    func allRoutines() async throws -> [Routine] {
        if failRead { throw CocoaError(.fileReadNoPermission) }
        return try await store.allRoutines()
    }
    func save(_ routine: Routine) async throws {
        if failSave { throw CocoaError(.fileWriteNoPermission) }
        try await store.save(routine)
    }
    func deleteRoutine(id: UUID) async throws { try await store.deleteRoutine(id: id) }
}

private actor FailingPlanProfile: ProfileRepository {
    func profile() async throws -> AthleteProfile { throw CocoaError(.fileReadNoPermission) }
    func save(_ profile: AthleteProfile) async throws { throw CocoaError(.fileWriteNoPermission) }
}

@MainActor
struct PlanImportDiagnosticsTests {
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let answer = """
        {"format":"overreach.plan","version":1,"routines":[
            {"id":"private-id","name":"Private routine","focus":"strength","exercises":["Squat (Barbell)"]}
        ]}
        """

    @Test func chatAcceptsOnlyOneSelectionWhileThePreviewIsLoading() async {
        let store = TestStore(exercises: [squat])
        let journal = PausingPlanJournal()
        let model = PlanImportModel(exercises: store, routines: store, progression: store, diagnostics: journal)
        let planner = ChatPlanner(importer: model, workouts: store)
        let first = Task { await planner.preview(answer) }
        while journal.pause == nil && model.errorMessage == nil { await Task.yield() }
        #expect(planner.isPreparingPreview)
        await planner.preview(answer.replacingOccurrences(of: "Private routine", with: "Other routine"))
        journal.pause?.resume()
        await first.value
        #expect(!planner.isPreparingPreview)
        #expect(!model.hasDeferredInput)
        #expect(model.preview?.routines.first?.name == "Private routine")
        #expect(journal.events.count == 1)
    }

    @Test func assistantSheetDefersTheResultOfAnAlreadyRunningRead() async {
        let store = TestStore(exercises: [squat])
        let journal = PausingPlanJournal()
        let model = PlanImportModel(exercises: store, routines: store, progression: store, diagnostics: journal)
        let first = Task { await model.readClipboard(answer) }
        while journal.pause == nil { await Task.yield() }
        model.assistantModalPresented = true
        journal.pause?.resume()
        await first.value
        #expect(!model.shouldPresentPreview)
        #expect(model.preview?.canImport == true)
        model.assistantDismissed()
        #expect(model.shouldPresentPreview)
        model.cancel()
        #expect(!model.shouldPresentPreview)
        model.assistantModalPresented = true
        await model.fileCouldNotBeOpened()
        #expect(!model.shouldPresentReadError)
        model.assistantDismissed()
        #expect(model.shouldPresentReadError)
        model.dismissError()
        #expect(model.canPresentDocument)
    }

    @Test func externalDocumentWaitsForAssistantDismissal() async {
        let store = TestStore(exercises: [squat])
        let model = PlanImportModel(exercises: store, routines: store, progression: store)
        model.assistantModalPresented = true
        #expect(!model.canPresentDocument)
        model.assistantModalPresented = false
        #expect(model.canPresentDocument)
        await model.read(text: answer)
        #expect(!model.canPresentDocument)
        model.cancel()
        #expect(model.canPresentDocument)
    }

    @Test func alreadyDeliveredInputWaitsForThePreviousPreviewAndError() async throws {
        let store = TestStore(exercises: [squat])
        let journal = PausingPlanJournal()
        let model = PlanImportModel(exercises: store, routines: store, progression: store, diagnostics: journal)
        let first = Task { await model.readClipboard(answer) }
        while journal.pause == nil { await Task.yield() }
        #expect(model.isReading)
        await model.fileCouldNotBeOpened()
        let other = answer.replacingOccurrences(of: "Private routine", with: "Other routine")
        #expect(await model.read(fileData: Data(other.utf8), filenameExtension: "json"))
        journal.pause?.resume()
        await first.value
        await model.readNextInput()
        #expect(model.preview?.routines.first?.name == "Private routine")
        model.cancel()
        await model.readNextInput()
        #expect(model.errorMessage != nil)
        await model.readNextInput()
        #expect(model.preview == nil)
        model.dismissError()
        await model.readNextInput()
        #expect(model.preview?.routines.first?.name == "Other routine")
        #expect(!model.hasDeferredInput)
        #expect(journal.events.map(\.outcome) == [.succeeded, .failed(reason: .decoding), .succeeded])
        #expect(try await store.allRoutines().isEmpty)
    }

    @Test(arguments: ["file", "clipboard"])
    func firstShortcutAfterUpdatingPreservesThePendingRequest(_ kind: String) throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let oldFile = directory.appendingPathComponent(PlanImportModel.pendingIntentFilename)
        if kind == PlanImportModel.fileIntentKind {
            try Data(answer.utf8).write(to: oldFile)
            defaults.set(oldFile.path, forKey: PlanImportModel.pendingIntentFilePathKey)
        }
        defaults.set(kind, forKey: PlanImportModel.pendingIntentKindKey)
        let queue = PlanShortcutQueue(defaults: defaults, directory: directory)
        #expect(queue.stage(Data("second".utf8)))
        let resumed = PlanShortcutQueue(defaults: defaults, directory: directory)
        let expected: PlanShortcutQueue.Request = kind == PlanImportModel.fileIntentKind ? .file(oldFile) : .clipboard
        #expect(resumed.takeNext() == expected)
        #expect(defaults.string(forKey: PlanImportModel.pendingIntentFilePathKey) == nil)
        guard case let .file(next) = resumed.takeNext() else { Issue.record("Missing new file"); return }
        #expect(try Data(contentsOf: next) == Data("second".utf8))
        #expect(resumed.takeNext() == nil)
        #expect(defaults.string(forKey: PlanImportModel.pendingIntentKindKey) == nil)
    }

    @Test func shortcutFilesRemainIndependentAcrossReadsAndQueuedPreviews() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let queue = PlanShortcutQueue(defaults: defaults)
        let first = Data(answer.utf8)
        let second = Data(answer.replacingOccurrences(of: "Private routine", with: "Other routine").utf8)
        #expect(queue.stage(first))
        guard case let .file(opened) = queue.takeNext() else { Issue.record("Missing first file"); return }
        #expect(queue.stage(second))
        queue.enqueueClipboard()
        #expect(queue.stage(first))
        #expect(try Data(contentsOf: opened) == first)
        try FileManager.default.removeItem(at: opened)
        #expect(!queue.stage(nil))
        #expect(!queue.stage(Data()))
        #expect(!queue.stage(Data(repeating: 0, count: PlanImportModel.maximumFileBytes + 1)))

        let resumed = PlanShortcutQueue(defaults: defaults)
        guard case let .file(next) = resumed.takeNext() else { Issue.record("Missing second file"); return }
        defer { try? FileManager.default.removeItem(at: next) }
        #expect(try Data(contentsOf: next) == second)
        #expect(resumed.takeNext() == .clipboard)
        guard case let .file(last) = resumed.takeNext() else { Issue.record("Missing last file"); return }
        defer { try? FileManager.default.removeItem(at: last) }
        #expect(try Data(contentsOf: last) == first)
        #expect(resumed.takeNext() == .unreadable)
        #expect(resumed.takeNext() == .invalidSize)
        #expect(resumed.takeNext() == .invalidSize)
        #expect(resumed.takeNext() == nil)
        #expect(defaults.string(forKey: PlanImportModel.pendingIntentKindKey) == nil)
    }

    @Test func retryAfterFileFailureClearsStaleStateAndNeverRecordsContents() async throws {
        let store = TestStore(exercises: [squat])
        let journal = PlanJournal()
        let model = PlanImportModel(exercises: store, routines: store, progression: store, diagnostics: journal)
        await model.read(text: answer)
        #expect(model.preview?.canImport == true)
        #expect(await model.confirm())
        #expect(model.resultMessage != nil)
        await model.fileCouldNotBeOpened()
        #expect(model.resultMessage == nil)
        #expect(model.errorMessage == "Could not open that file.")
        model.dismissError()
        #expect(model.errorMessage == nil)
        await model.read(fileData: Data(answer.utf8))
        #expect(model.preview?.canImport == true)
        #expect(model.errorMessage == nil)
        #expect(await model.confirm())
        #expect(try await store.allRoutines().count == 1)
        let events = await journal.events
        #expect(events.map(\.operation) == [.planPreview, .planImport, .planPreview, .planPreview, .planImport])
        #expect(events.map(\.outcome) == [
            .succeeded, .succeeded, .failed(reason: .decoding), .succeeded, .succeeded
        ])
        let encoded = try #require(String(data: JSONEncoder().encode(events), encoding: .utf8))
        #expect(!encoded.contains("Private routine"))
        #expect(!encoded.contains("private-id"))
        #expect(!encoded.contains("Squat"))
    }

    @Test func lateInputPreservesAnEarlierPreviewAndUnacknowledgedError() async throws {
        let store = TestStore(exercises: [squat])
        let journal = PlanJournal()
        let model = PlanImportModel(exercises: store, routines: store, progression: store, diagnostics: journal)
        await model.read(text: answer)
        await model.fileSizeInvalid()
        #expect(model.preview?.routines.first?.name == "Private routine")
        model.cancel()
        await model.readNextInput()
        #expect(model.preview == nil)
        #expect(model.errorMessage == "Choose a non-empty plan file smaller than 1 MB.")
        #expect(!(await model.confirm()))
        #expect(try await store.allRoutines().isEmpty)
        await model.read(pasted: ["not JSON"])
        #expect(model.errorMessage != nil)
        #expect(model.preview == nil)
        model.dismissError()
        await model.readNextInput()
        #expect(model.preview?.canImport == false)
        #expect(!(await model.confirm()))
        #expect(try await store.allRoutines().isEmpty)
        #expect(await journal.events.map(\.outcome) == [
            .succeeded, .failed(reason: .invalidPlan), .failed(reason: .invalidPlan),
            .failed(reason: .decoding), .failed(reason: .invalidPlan)
        ])
    }

    @Test func failedSaveKeepsPreviewAndCanBeRetried() async throws {
        let store = TestStore(exercises: [squat])
        let routines = FailingPlanRoutines(store)
        let journal = PlanJournal()
        let model = PlanImportModel(exercises: store, routines: routines, progression: store, diagnostics: journal)
        await model.read(text: answer)
        await routines.configure(save: true)
        #expect(!(await model.confirm()))
        #expect(model.preview?.canImport == true)
        #expect(model.errorMessage != nil)
        #expect(try await store.allRoutines().isEmpty)
        await routines.configure()
        #expect(await model.confirm())
        #expect(model.errorMessage == nil)
        #expect(await journal.events.map(\.outcome) == [.succeeded, .failed(reason: .persistence), .succeeded])
    }

    @Test func failedProfileReadDoesNotUseAnEmptyProfile() async throws {
        let store = TestStore(exercises: [squat])
        let journal = PlanJournal()
        let model = PlanImportModel(exercises: store, routines: store, progression: store,
                                    profiles: FailingPlanProfile(), diagnostics: journal)
        await model.read(text: answer)
        #expect(model.preview == nil)
        #expect(model.errorMessage != nil)
        #expect(!(await model.confirm()))
        #expect(try await store.allRoutines().isEmpty)
        #expect(await journal.events.map(\.outcome) == [.failed(reason: .persistence), .failed(reason: .invalidPlan)])
    }

    @Test(arguments: ["json", "overreach"])
    func missingRoutineIsReportedWithoutWriting(_ ext: String) async throws {
        let store = TestStore(exercises: [squat])
        let journal = PlanJournal()
        let model = PlanImportModel(exercises: store, routines: store, progression: store,
                                    profiles: store, diagnostics: journal)
        let plan = """
            {"format":"overreach.plan","version":2,"mode":"extend","blocks":[
                {"focus":"mixed","weeks":1,"routines":["Private missing"],"isDeload":true},
                {"focus":"mixed","weeks":1,"routines":["Private missing"],"isDeload":true}
            ]}
            """
        #expect(await model.read(fileData: Data(plan.utf8), filenameExtension: ext))
        #expect(model.preview?.issues.first?.contains("Private missing") == true)
        #expect(model.preview?.correction != nil)
        #expect(model.preview?.canImport == false)
        #expect(await journal.events.map(\.outcome) == [.failed(reason: .missingRoutine)])
        #expect(!(await model.confirm()))
        #expect(try await store.allRoutines().isEmpty)
        #expect(try await store.profile().declaredBlocks.isEmpty)
    }

    @Test func cancellingClearsPreviousMessages() async {
        let store = TestStore(exercises: [squat])
        let model = PlanImportModel(exercises: store, routines: store, progression: store)
        await model.read(text: answer)
        #expect(await model.confirm())
        model.isShowingPreview = false
        #expect(model.resultMessage != nil)
        model.cancel()
        #expect(model.resultMessage == nil)
        await model.fileCouldNotBeOpened()
        model.cancel()
        #expect(model.errorMessage == nil)
    }

    @Test func fileFailuresDistinguishWrongTypeAndUnreadableBytes() async {
        let store = TestStore(exercises: [squat])
        let journal = PlanJournal()
        let model = PlanImportModel(exercises: store, routines: store, progression: store, diagnostics: journal)
        #expect(!(await model.read(fileData: Data("{}".utf8), filenameExtension: "json")))
        #expect(model.errorMessage ==
            "This file is not an Overreach plan. Choose a .overreach file or JSON with its format.")
        model.dismissError()
        #expect(!(await model.read(fileData: Data([0xff]), filenameExtension: "overreach")))
        #expect(model.errorMessage == "Could not open that file.")
        #expect(await journal.events.map(\.outcome) == [.failed(reason: .invalidPlan), .failed(reason: .decoding)])
    }
}
