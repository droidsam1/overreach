import Domain
import Foundation
import Observation
import PresentationKit

/// A notice can open Settings with the operation or the specific attempt selected.
public enum DiagnosticRoute: Equatable, Sendable {
    case operation(DiagnosticOperation)
    case attempt(UUID)
}

@MainActor
@Observable
public final class DiagnosticsModel {
    public private(set) var events: [DiagnosticEvent] = []
    public var operation: DiagnosticOperation?
    public var selectedOperation: DiagnosticOperation? {
        get { operation }
        set { filter(newValue) }
    }
    public var isPresented = false
    public private(set) var attempt: UUID?
    public private(set) var clearFailed = false
    private let journal: any DiagnosticJournal
    private let build: String
    private let system: String
    private let zone: @Sendable (Date) -> Int

    public init(
        journal: any DiagnosticJournal, build: String, system: String,
        zone: @escaping @Sendable (Date) -> Int = { TimeZone.current.secondsFromGMT(for: $0) }
    ) {
        self.journal = journal
        self.build = build
        self.system = system
        self.zone = zone
    }

    public var visible: [DiagnosticEvent] {
        events.filter { event in
            (operation == nil || event.operation == operation) && (attempt == nil || event.attemptID == attempt)
        }
    }

    public func select(_ route: DiagnosticRoute) {
        isPresented = true
        switch route {
        case let .operation(value): operation = value; attempt = nil
        case let .attempt(value): operation = nil; attempt = value
        }
    }

    public func resetFilter() { operation = nil; attempt = nil }
    public func filter(_ operation: DiagnosticOperation?) { self.operation = operation; attempt = nil }
    public func load() async { events = await journal.events() }

    public func clear() async {
        do {
            try await journal.clear()
            clearFailed = false
        } catch { clearFailed = true }
        await load()
    }

    /// The same text is previewed and shared. Only fixed labels and journal fields are included.
    public var report: String {
        var lines = [L10n.format("App build: {1}", build), L10n.format("iOS version: {1}", system)]
        for event in visible {
            let offset = zone(event.date)
            let sign = offset < 0 ? "-" : "+"
            let minutes = abs(offset) / 60
            let stamp = ISO8601DateFormatter().string(from: event.date)
            let zoneText = String(format: "%@%02d:%02d", sign, minutes / 60, minutes % 60)
            let counts = event.counts.map {
                L10n.format("Decoded {1}, skipped {2}", String($0.decoded), String($0.skipped))
            }
            let detail = counts.map { " · " + $0 } ?? ""
            let title = Self.title(event.operation)
            let outcome = Self.title(event.outcome)
            lines.append("\(stamp) (UTC\(zoneText)) · \(title) · \(outcome)\(detail)")
        }
        return lines.joined(separator: "\n")
    }

    public static func title(_ operation: DiagnosticOperation) -> String {
        switch operation {
        case .historyImportFile, .historyImportPreview, .historyImportCommit: importTitle(operation)
        case .backupFile, .backupPreview, .backupRestore, .backupRestoreWrite,
             .backupExport, .backupWrite, .backupFolder:
            backupTitle(operation)
        case .weatherForecast, .weatherSetup, .garminSync, .garminCredentials, .garminRequest,
             .garminParsing, .garminPersistence: sourceTitle(operation)
        case .healthRead, .healthWrite, .healthAuthorization, .healthDelete, .trainingAssessment,
             .restAlert, .planPreview, .planImport: healthTitle(operation)
        case .planLoad, .planSave, .planSchedule, .routineLoad, .routineSave, .routineDelete:
            planTitle(operation)
        default: workoutTitle(operation)
        }
    }

    private static func sourceTitle(_ operation: DiagnosticOperation) -> String {
        switch operation {
        case .weatherForecast: L10n.text("Weather forecast")
        case .weatherSetup: L10n.text("Weather setup")
        case .garminSync: L10n.text("Garmin sync")
        case .garminCredentials: L10n.text("Garmin credentials")
        case .garminRequest: L10n.text("Garmin request")
        case .garminParsing: L10n.text("Garmin parsing")
        case .garminPersistence: L10n.text("Garmin storage")
        default: L10n.text("Weather forecast")
        }
    }

    private static func healthTitle(_ operation: DiagnosticOperation) -> String {
        switch operation {
        case .healthRead: L10n.text("Health read")
        case .healthWrite: L10n.text("Health write")
        case .healthAuthorization: L10n.text("Health authorization")
        case .healthDelete: L10n.text("Health delete")
        case .trainingAssessment: L10n.text("Training assessment")
        case .restAlert: L10n.text("Rest alert")
        case .planPreview: L10n.text("Plan preview")
        case .planImport: L10n.text("Plan import")
        default: L10n.text("Training assessment")
        }
    }

    private static func importTitle(_ operation: DiagnosticOperation) -> String {
        switch operation {
        case .historyImportFile: L10n.text("History import file")
        case .historyImportPreview: L10n.text("History import preview")
        case .historyImportCommit: L10n.text("History import")
        default: L10n.text("History import")
        }
    }

    private static func backupTitle(_ operation: DiagnosticOperation) -> String {
        switch operation {
        case .backupFile: L10n.text("Backup file")
        case .backupPreview: L10n.text("Backup preview")
        case .backupRestore: L10n.text("Backup restore")
        case .backupRestoreWrite: L10n.text("Backup restore writes")
        case .backupExport: L10n.text("Backup export")
        case .backupWrite: L10n.text("Backup save")
        case .backupFolder: L10n.text("Backup folder")
        default: L10n.text("Backup")
        }
    }

    private static func planTitle(_ operation: DiagnosticOperation) -> String {
        switch operation {
        case .planLoad: L10n.text("Plan load")
        case .planSave: L10n.text("Plan save")
        case .planSchedule: L10n.text("Plan scheduling")
        case .routineLoad: L10n.text("Routine load")
        case .routineSave: L10n.text("Routine save")
        case .routineDelete: L10n.text("Routine deletion")
        default: L10n.text("Plan")
        }
    }

    private static func workoutTitle(_ operation: DiagnosticOperation) -> String {
        switch operation {
        case .workoutDraftSave: L10n.text("Workout draft save")
        case .workoutDraftRead: L10n.text("Workout draft read")
        case .workoutDraftClear: L10n.text("Workout draft removal")
        case .workoutStart: L10n.text("Workout start")
        case .workoutResume: L10n.text("Workout resume")
        case .workoutLog: L10n.text("Workout set logging")
        case .workoutCompletion: L10n.text("Workout completion")
        default: trainingTitle(operation)
        }
    }

    private static func trainingTitle(_ operation: DiagnosticOperation) -> String {
        switch operation {
        case .trainingMetrics: L10n.text("Training metrics")
        case .trainingRuns: L10n.text("Training runs")
        case .trainingHistory: L10n.text("Training history")
        case .trainingCheckIn: L10n.text("Training check-in")
        default: L10n.text("Training assessment")
        }
    }

    private static func title(_ outcome: DiagnosticOutcome) -> String {
        switch outcome {
        case .succeeded: L10n.text("Succeeded")
        case .empty: L10n.text("Empty result")
        case .partial: L10n.text("Partial result")
        case let .usedFallback(reason): L10n.format("Used fallback: {1}", title(reason))
        case let .failed(reason): L10n.format("Failed: {1}", title(reason))
        case .cancelled: L10n.text("Cancelled")
        }
    }

    private static func title(_ reason: DiagnosticFailure) -> String {
        switch reason {
        case .notConfigured: L10n.text("Not configured")
        case .unauthorized: L10n.text("Unauthorized")
        case .permissionDenied: L10n.text("Permission denied")
        case .rateLimited: L10n.text("Rate limited")
        case .transport: L10n.text("Transport error")
        case .decoding: L10n.text("Decoding error")
        case .persistence: L10n.text("Storage error")
        case .unavailable: L10n.text("Unavailable")
        case .unknown: L10n.text("Unknown error")
        case .invalidPlan: L10n.text("Invalid plan")
        case .missingRoutine: L10n.text("Missing routine")
        case .missingInputs: L10n.text("Missing inputs")
        case .calculation: L10n.text("Calculation error")
        case .conflict: L10n.text("Conflicting change")
        }
    }
}
