import Domain
import Foundation
import Observation

/// The optional questions of a finished strength session: its effort on the CR-10 scale and notes.
///
/// Session effort feeds training load and deload detection in place of per-set effort
/// (`run-effort-heart-rate` and `load-effort-coverage` in `docs/evidence.md`).
@MainActor
@Observable
public final class SessionFeedbackModel {
    public let choices = Array(1...10)
    /// The stored effort, 1–10; `nil` = not answered.
    public private(set) var effort: Double?
    /// The notes field. It starts with the stored notes.
    public var notes = ""
    private var storedNotes = ""
    /// False until the stored session is read: nothing is written over values not yet shown.
    public private(set) var isReady = false
    public private(set) var errorMessage: String?

    private let sessionID: UUID
    private let startedAt: Date
    private let workouts: any WorkoutRepository
    private let backup: (any BackupService)?
    private let onSaved: @MainActor (StrengthSession) -> Void
    private let clock: @Sendable () -> Date
    @ObservationIgnored private var lastSave: Task<Void, Never>?

    public init(
        sessionID: UUID, startedAt: Date, workouts: any WorkoutRepository, backup: (any BackupService)? = nil,
        onSaved: @escaping @MainActor (StrengthSession) -> Void = { _ in },
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.sessionID = sessionID
        self.startedAt = startedAt
        self.workouts = workouts
        self.backup = backup
        self.onSaved = onSaved
        self.clock = clock
    }

    public var title: String { L10n.text("After your session (optional)") }
    public var question: String { L10n.text("How hard was the whole session?") }
    public var scaleHint: String { L10n.text("1 = very easy · 10 = maximal effort") }
    public var notesTitle: String { L10n.text("Sensations or anything worth remembering") }
    public var saveNotesTitle: String { L10n.text("Save note") }
    public var checkInTitle: String { L10n.text("Log today's soreness or discomfort") }

    public var selected: Int? { effort.flatMap { Int(exactly: $0) } }

    /// A stored effort between two choices, e.g. from an import.
    public var savedText: String? {
        guard let effort, selected == nil else { return nil }
        return L10n.format("Saved: {1}", effort.formatted())
    }

    public var canSaveNotes: Bool { isReady && Self.trimmed(notes) != Self.trimmed(storedNotes) }

    public func load() async {
        guard !isReady else { return }
        do {
            guard let session = try await storedSession(), !isReady else { return }
            effort = session.sessionRPE
            storedNotes = session.notes ?? ""
            notes = storedNotes
            errorMessage = nil
            isReady = true
        } catch {
            errorMessage = L10n.text("Could not load your history.")
        }
    }

    /// Saves the chosen effort; choosing the saved one again clears it.
    public func select(_ value: Int) async {
        guard isReady, choices.contains(value) else { return }
        let chosen: Double? = effort == Double(value) ? nil : Double(value)
        await save { $0.sessionRPE = chosen }
    }

    public func saveNotes() async {
        guard canSaveNotes else { return }
        let text = Self.trimmed(notes)
        await save { $0.notes = text.isEmpty ? nil : text }
    }

    /// Changes the stored session, one save after another, so two quick answers cannot undo each other.
    private func save(_ change: @escaping @MainActor (inout StrengthSession) -> Void) async {
        let previous = lastSave
        let task = Task { @MainActor in
            await previous?.value
            await self.write(change)
        }
        lastSave = task
        await task.value
    }

    private func write(_ change: @MainActor (inout StrengthSession) -> Void) async {
        do {
            guard var session = try await storedSession() else {
                errorMessage = L10n.text("Could not save your answer. Try again.")
                return
            }
            change(&session)
            try await workouts.save(session)
            effort = session.sessionRPE
            storedNotes = session.notes ?? ""
            errorMessage = nil
            onSaved(session)
            await backup?.backUpIfConfigured(now: clock())
        } catch {
            errorMessage = L10n.text("Could not save your answer. Try again.")
        }
    }

    private func storedSession() async throws -> StrengthSession? {
        try await workouts.sessions(from: startedAt.addingTimeInterval(-1), to: startedAt.addingTimeInterval(1))
            .first { $0.id == sessionID }
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
