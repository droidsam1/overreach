import Foundation

// The local diagnostic journal (ADR-0076). Events hold fixed cases, a random attempt ID and a time, and nothing else:
// there is no free-text field, so secrets, URLs, response bodies, personal and health data cannot enter it.

/// The operation that was attempted. Add a case when a new boundary is recorded; never rename a raw value.
public enum DiagnosticOperation: String, Codable, CaseIterable, Sendable {
    case weatherForecast, weatherSetup, garminSync, healthRead, healthWrite, trainingAssessment
    case workoutDraftSave, workoutCompletion, restAlert
    case garminCredentials, garminRequest, garminParsing, garminPersistence
    case healthAuthorization, healthDelete
    case workoutStart, workoutResume, workoutLog, workoutDraftRead, workoutDraftClear
    case planPreview, planImport
    case trainingMetrics, trainingRuns, trainingHistory, trainingCheckIn
    case planLoad, planSave, planSchedule, routineLoad, routineSave, routineDelete
    case historyLoad, historyCalendarLoad, historyEdit, historyDelete, historyRoutineSave
    case exercisesLoad, exerciseSave, exerciseMerge, exerciseSettingsLoad, exerciseSettingsSave
    case historyImportFile, historyImportPreview, historyImportCommit
    case backupFile, backupPreview, backupRestore, backupRestoreWrite, backupExport, backupWrite, backupFolder
    case trendsLoad
}

/// Why an operation failed. Callers map errors to a case; error text is never stored.
public enum DiagnosticFailure: String, Codable, CaseIterable, Sendable {
    case notConfigured, unauthorized, permissionDenied, rateLimited, transport, decoding, persistence
    case unavailable, unknown
    case invalidPlan, missingRoutine, missingInputs, calculation, conflict
}

public enum DiagnosticOutcome: Codable, Hashable, Sendable {
    case succeeded
    /// The operation worked and had nothing to return.
    case empty
    case partial
    /// Stored data was shown because the fresh read failed.
    case usedFallback(reason: DiagnosticFailure)
    case failed(reason: DiagnosticFailure)
    case cancelled
}

public extension DiagnosticOutcome {
    static func persistenceFailure(_ error: any Error) -> Self {
        error is CancellationError || Task.isCancelled ? .cancelled : .failed(reason: .persistence)
    }
}

/// Counts contain no source records or identifiers.
public struct DiagnosticCounts: Codable, Hashable, Sendable {
    public let decoded: Int
    public let skipped: Int

    public init(decoded: Int, skipped: Int) {
        self.decoded = max(0, decoded)
        self.skipped = max(0, skipped)
    }
}

public struct DiagnosticEvent: Codable, Hashable, Sendable {
    /// Correlates the events of one attempt with the notice the app shows for it.
    public let attemptID: UUID
    public let operation: DiagnosticOperation
    public let outcome: DiagnosticOutcome
    public let date: Date
    public let counts: DiagnosticCounts?

    public init(
        attemptID: UUID, operation: DiagnosticOperation, outcome: DiagnosticOutcome, date: Date,
        counts: DiagnosticCounts? = nil
    ) {
        self.attemptID = attemptID
        self.operation = operation
        self.outcome = outcome
        self.date = date
        self.counts = counts
    }
}

/// Where operation boundaries record. Recording never throws: diagnostics must not change what the operation does.
public protocol DiagnosticSink: Sendable {
    func record(_ event: DiagnosticEvent) async
}

public protocol DiagnosticJournal: DiagnosticSink {
    /// Retained events, oldest first.
    func events() async -> [DiagnosticEvent]
    func clear() async throws
}

/// For previews and tests that do not look at diagnostics.
public struct DiscardingDiagnosticJournal: DiagnosticJournal {
    public init() {}
    public func record(_ event: DiagnosticEvent) async {}
    public func events() async -> [DiagnosticEvent] { [] }
    public func clear() async throws {}
}

/// One attempt of an operation. Its `id` goes to the notice; `finish` records the outcome under the same ID.
public struct DiagnosticAttempt: Sendable {
    public let id: UUID
    public let operation: DiagnosticOperation
    private let sink: any DiagnosticSink
    private let now: @Sendable () -> Date

    public init(
        _ operation: DiagnosticOperation, sink: any DiagnosticSink, id: UUID = UUID(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.id = id
        self.operation = operation
        self.sink = sink
        self.now = now
    }

    public func finish(_ outcome: DiagnosticOutcome, counts: DiagnosticCounts? = nil) async {
        let event = DiagnosticEvent(
            attemptID: id, operation: operation, outcome: outcome, date: now(), counts: counts
        )
        await sink.record(event)
    }
}

public extension DiagnosticFailure {
    var requiresBackoff: Bool {
        switch self {
        case .rateLimited, .unauthorized, .permissionDenied: true
        default: false
        }
    }
}

/// Correlates the reads and assessment of one refresh without retaining source content.
public struct DiagnosticTrace: Sendable {
    public let id: UUID
    private let sink: any DiagnosticSink

    public init(sink: any DiagnosticSink, id: UUID = UUID()) {
        self.id = id
        self.sink = sink
    }

    public func record(_ operation: DiagnosticOperation, _ outcome: DiagnosticOutcome) async {
        await DiagnosticAttempt(operation, sink: sink, id: id).finish(outcome)
    }
}
