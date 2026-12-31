import Domain
import Foundation
import Observation
import PresentationKit

/// Import of training history from a Strong CSV export (ADR-0011): read → preview → confirm → save.
/// Re-importing the same file is safe: imported ids are stable, so sessions are replaced, not duplicated.
@MainActor
@Observable
public final class ImportModel {
    public enum State: Equatable {
        case idle
        case preview
        case importing
        case done(sessions: Int, sets: Int)
        case failed(String)
    }

    public var weightUnit: WeightUnit = .kilograms
    public private(set) var diagnosticAttemptID: UUID?
    public private(set) var state: State = .idle
    public private(set) var preview: ImportPreview?
    /// Sessions saved so far while importing, for the progress bar.
    public private(set) var importedSessions = 0
    /// Exercises the last import added without muscles, to point the user to the exercise list.
    public private(set) var lastImportNewExercises = 0

    /// Sessions written per batch: large enough to be fast, small enough to show progress and keep memory low.
    static let batchSize = 100

    private var csv: String?
    private var previewWeightUnit: WeightUnit?
    private let diagnostics: any DiagnosticSink
    private var attemptID = UUID()
    private let profiles: (any ProfileRepository)?
    private let importer: any TrainingHistoryImporter
    private let workouts: any WorkoutRepository
    private let exercises: any ExerciseRepository

    // MARK: Screen state

    /// Names of the exercises the import would add without muscles.
    public var newExerciseNames: [String] { preview?.newExercises.map(\.name) ?? [] }

    public var skippedLineCount: Int { preview?.skippedLines.count ?? 0 }

    /// Sessions saved and total while importing; `nil` when the total is unknown.
    public var progress: (done: Int, total: Int)? {
        guard state == .importing, let total = preview?.sessions.count, total > 0 else { return nil }
        return (importedSessions, total)
    }

    public init(
        importer: any TrainingHistoryImporter,
        workouts: any WorkoutRepository,
        exercises: any ExerciseRepository,
        profiles: (any ProfileRepository)? = nil,
        diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal()
    ) {
        self.importer = importer
        self.workouts = workouts
        self.exercises = exercises
        self.profiles = profiles
        self.diagnostics = diagnostics
    }

    public func loadDefaultWeightUnit() async {
        let previousUnit = weightUnit
        guard csv == nil, let profile = try? await profiles?.profile(),
              csv == nil, weightUnit == previousUnit else { return }
        weightUnit = profile.weightUnit
    }

    /// Reads the file's text (UTF-8, falling back to Latin-1) and builds a preview.
    public func load(fileData: Data) async {
        guard state != .importing else { return }
        diagnosticAttemptID = nil
        attemptID = UUID()
        let file = DiagnosticAttempt(.historyImportFile, sink: diagnostics, id: attemptID)
        let decoded = String(data: fileData, encoding: .utf8) ?? String(data: fileData, encoding: .isoLatin1)
        guard let text = decoded else {
            await file.finish(.failed(reason: .decoding))
            diagnosticAttemptID = file.id
            state = .failed(L10n.text("The file is not a text CSV."))
            return
        }
        await file.finish(.succeeded)
        csv = text
        await refreshPreview()
    }

    /// Rebuilds the preview, e.g. after changing the weight unit.
    public func refreshPreview() async {
        guard state != .importing, let csv else { return }
        let attempt = DiagnosticAttempt(.historyImportPreview, sink: diagnostics, id: attemptID)
        let unit = weightUnit
        preview = nil
        do {
            let catalog = try await exercises.allExercises()
            let importer = importer
            // Large exports (thousands of sets) are parsed off the main actor.
            let result = try await Task.detached {
                try importer.preview(csv: csv, weightUnit: unit, catalog: catalog)
            }.value
            guard state != .importing, self.csv == csv, weightUnit == unit else { return }
            if !result.skippedLines.isEmpty { diagnosticAttemptID = attempt.id }
            preview = result
            previewWeightUnit = unit
            state = .preview
            await attempt.finish(result.skippedLines.isEmpty ? .succeeded : .partial,
                counts: DiagnosticCounts(decoded: result.sessions.count, skipped: result.skippedLines.count))
        } catch {
            guard state != .importing, self.csv == csv, weightUnit == unit else { return }
            diagnosticAttemptID = attempt.id
            state = .failed(Self.message(for: error))
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .decoding))
        }
    }

    /// Saves new exercises first (so sessions never point to missing exercises), then the sessions.
    public func confirm() async {
        guard state == .preview, let preview, previewWeightUnit == weightUnit else { return }
        state = .importing
        let attempt = DiagnosticAttempt(.historyImportCommit, sink: diagnostics, id: attemptID)
        importedSessions = 0
        var savedExercises = 0
        do {
            for exercise in preview.newExercises {
                try await exercises.save(exercise)
                savedExercises += 1
            }
            var start = 0
            while start < preview.sessions.count {
                let batch = Array(preview.sessions[start..<min(start + Self.batchSize, preview.sessions.count)])
                try await saveBatch(batch)
                start += batch.count
                importedSessions = start
            }
            lastImportNewExercises = preview.newExercises.count(where: \.needsMuscleMapping)
            state = .done(sessions: preview.sessions.count, sets: preview.setCount)
            self.preview = nil
            csv = nil
            await attempt.finish(.succeeded, counts: DiagnosticCounts(decoded: importedSessions, skipped: 0))
        } catch {
            let failure: DiagnosticOutcome = error is CancellationError ? .cancelled : .failed(reason: .persistence)
            let outcome: DiagnosticOutcome = importedSessions > 0 || savedExercises > 0 ? .partial : failure
            await attempt.finish(outcome, counts: DiagnosticCounts(decoded: importedSessions, skipped: 0))
            diagnosticAttemptID = attempt.id
            state = .failed(L10n.text("Import stopped. Already imported sessions are kept; importing again is safe."))
        }
    }

    private func saveBatch(_ batch: [StrengthSession]) async throws {
        do {
            try await workouts.save(batch)
        } catch {
            if let current = try? await workouts.readableSessions() {
                let saved = Set(current)
                importedSessions += batch.count(where: { saved.contains($0) })
            }
            throw error
        }
    }

    /// The chosen file could not be opened, so there is nothing to read.
    public func fileCouldNotBeOpened() async {
        let attempt = DiagnosticAttempt(.historyImportFile, sink: diagnostics)
        await attempt.finish(.failed(reason: .unavailable))
        reset()
        diagnosticAttemptID = attempt.id
        state = .failed(L10n.text("Could not open that file. Try choosing it again."))
    }

    public func pickerCancelled() async {
        await DiagnosticAttempt(.historyImportFile, sink: diagnostics).finish(.cancelled)
    }

    private static func message(for error: any Error) -> String {
        switch error as? HistoryImportError {
        case .emptyFile:
            L10n.text("The file is empty. Export it again from Strong.")
        case let .missingColumns(columns):
            L10n.format(
                "This file is missing these columns: {1}. Export it again from Strong.",
                columns.joined(separator: ", ")
            )
        case nil:
            L10n.text("Could not read this file. Check that it is a CSV exported from Strong.")
        }
    }

    public func reset() {
        diagnosticAttemptID = nil
        preview = nil
        csv = nil
        state = .idle
    }
}
