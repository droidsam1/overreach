import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

public struct MaintenanceDoseRow: Identifiable, Sendable {
    public let id: Int
    public let title: String
    public let before: Int
    public let after: Int
}

/// A separate editor: nothing is persisted until the athlete reviews and confirms the dose.
@MainActor
@Observable
public final class MaintenanceModel {
    public let introduction = L10n.text(
        "Choose a temporary strength dose while running or other priorities take more time. "
            + "This is not a recovery deload."
    )
    public let dateAdvice = L10n.text(
        "Choose start, end and review dates. Review must fall within the block. "
            + "Dates do not predict when strength or muscle might be lost."
    )
    public let doseAdvice = L10n.text(
        "Half the planned working sets, rounded up, is an editable starting heuristic. "
            + "It is not a guaranteed maintenance dose."
    )
    public let missingPlanAdvice = L10n.text(
        "No known planned working sets. Add a routine prescription or exercise progression settings, "
            + "then reload the preview."
    )
    public let unknownAdvice = L10n.text(
        "No recorded history establishes a guaranteed dose. Compare logged performance descriptively; "
            + "estimated 1RM does not measure muscle size."
    )
    public let loadingAdvice = L10n.text(
        "Keep familiar, tolerable loading. Do not increase load or effort to replace removed sets. "
            + "Readiness, symptoms and recovery reductions still take precedence."
    )
    public var start: Date
    public var end: Date
    public var review: Date
    public var priority: StrengthMaintenancePriority = .strengthRetention
    public private(set) var doses: [StrengthMaintenanceDose] = []
    public private(set) var errorMessage: String?
    public private(set) var isSaving = false
    public private(set) var didSave = false
    public private(set) var canUndo = false
    private var snapshot: MaintenancePlanning.Snapshot?
    private var undoIntent: StrengthMaintenanceIntent?
    private var savedIntent: StrengthMaintenanceIntent?
    private let diagnostics: any DiagnosticSink
    private let planning: MaintenancePlanning
    private let profiles: any ProfileRepository
    private let calendar: Calendar
    private enum SaveError: Error { case stale }
    private enum RetryAction {
        case load
        case save(StrengthMaintenanceIntent?, expected: StrengthMaintenanceIntent?, validateSnapshot: Bool)
    }
    private var retryAction: RetryAction?

    public init(planning: MaintenancePlanning, profiles: any ProfileRepository, now: Date,
                calendar: Calendar = .current, diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal()) {
        self.diagnostics = diagnostics
        self.planning = planning
        self.profiles = profiles
        self.calendar = calendar
        start = now
        end = now
        review = now
    }

    public var rows: [MaintenanceDoseRow] {
        guard let snapshot else { return [] }
        return doses.enumerated().map { index, dose in
            let exercise = snapshot.exercises.first { $0.id == dose.exerciseID }
            let routine = snapshot.routines.first { $0.id == dose.routineID }
            return MaintenanceDoseRow(id: index,
                title: (routine?.name ?? L10n.text("Routine")) + " · "
                    + (exercise?.displayName ?? L10n.text("An exercise")),
                before: dose.originalSets, after: dose.sets)
        }
    }

    public var projection: String {
        guard let weekly = snapshot?.weeklySets(doses: doses, start: CalendarDay(start, calendar: calendar),
                                                intentEnd: CalendarDay(end, calendar: calendar),
                                                calendar: calendar) else {
            return L10n.text("Weekly projection unavailable. Set a rotation or dated strength sessions in Plan.")
        }
        let basis = weekly.isDated ? L10n.text("First seven days of dated sessions.")
            : L10n.text("Full-week rotation average.")
        return basis + " " + L10n.format("Selected exercises per week: {1} → {2} working sets. Frequency unchanged.",
                           Format().number(weekly.before), Format().number(weekly.after))
    }

    public var canConfirm: Bool {
        !isSaving && !doses.isEmpty && intent?.isValid == true && intent != snapshot?.profile.strengthMaintenance
    }
    public var hasIntent: Bool { snapshot?.profile.strengthMaintenance != nil }

    private var intent: StrengthMaintenanceIntent? {
        guard let snapshot else { return nil }
        return StrengthMaintenanceIntent(
            start: CalendarDay(start, calendar: calendar), end: CalendarDay(end, calendar: calendar),
            review: CalendarDay(review, calendar: calendar), priority: priority,
            exerciseIDs: Set(doses.map(\.exerciseID)), muscleGroups: snapshot.muscles(for: doses), doses: doses
        )
    }

    public func load() async {
        let attempt = DiagnosticAttempt(.planLoad, sink: diagnostics)
        let isRetry = errorMessage != nil
        let savedStart = start
        let savedEnd = end
        let savedReview = review
        let savedPriority = priority
        let savedDoses = doses
        do {
            let loaded = try await planning.snapshot()
            let previousSnapshot = snapshot
            snapshot = loaded
            if isRetry, let previousSnapshot {
                restoreDraft(start: savedStart, end: savedEnd, review: savedReview,
                             priority: savedPriority, doses: savedDoses)
                if previousSnapshot.profile.strengthMaintenance != loaded.profile.strengthMaintenance {
                    errorMessage = L10n.text("The plan changed. Review the refreshed preview before confirming.")
                    retryAction = .load
                    await attempt.finish(.failed(reason: .conflict))
                    return
                }
            } else if isRetry {
                restoreDraft(start: savedStart, end: savedEnd, review: savedReview,
                             priority: savedPriority, doses: savedDoses)
            } else if let intent = loaded.profile.strengthMaintenance {
                start = intent.start.startDate(in: calendar)
                end = intent.end.startDate(in: calendar)
                review = intent.review.startDate(in: calendar)
                priority = intent.priority
                let current = loaded.doses(exerciseIDs: intent.exerciseIDs).filter { row in
                    intent.doses.contains { $0.routineID == row.routineID && $0.exerciseID == row.exerciseID }
                }
                doses = current.map { row in
                    var edited = row
                    if let saved = intent.doses.first(where: {
                        $0.routineID == row.routineID && $0.exerciseID == row.exerciseID
                    }) { edited.sets = min(row.originalSets, max(1, saved.sets)) }
                    return edited
                }
            } else if !isRetry {
                doses = loaded.doses(exerciseIDs: Set(loaded.routines.flatMap(\.exerciseIDs)))
            }
            errorMessage = nil
            retryAction = nil
            await attempt.finish(.succeeded)
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not load your plan.")
            retryAction = .load
        }
    }

    private func restoreDraft(start: Date, end: Date, review: Date, priority: StrengthMaintenancePriority,
                              doses: [StrengthMaintenanceDose]) {
        self.start = start
        self.end = end
        self.review = review
        self.priority = priority
        self.doses = doses
    }

    /// Retry the operation that failed while keeping the athlete's edited dose in memory.
    public func retryFailedOperation() async {
        switch retryAction ?? .load {
        case .load:
            await load()
        case let .save(intent, expected, validateSnapshot):
            await save(intent, expected: expected, validateSnapshot: validateSnapshot,
                       retryAction: .save(intent, expected: expected, validateSnapshot: validateSnapshot))
        }
    }

    public func setSets(_ count: Int, at index: Int) {
        guard doses.indices.contains(index), !isSaving else { return }
        doses[index].sets = max(1, min(doses[index].originalSets, count))
        didSave = false
    }

    /// Removing a row limits the intent to the remaining exercises; the routine itself is unchanged.
    public func exclude(at index: Int) {
        guard doses.indices.contains(index), !isSaving else { return }
        doses.remove(at: index)
        didSave = false
    }

    public func useHalfExample() {
        guard let snapshot, !isSaving else { return }
        doses = snapshot.doses(exerciseIDs: Set(doses.map(\.exerciseID))).filter { row in
            doses.contains { $0.routineID == row.routineID && $0.exerciseID == row.exerciseID }
        }
        didSave = false
    }

    public func resetScope() {
        guard let snapshot, !isSaving else { return }
        doses = snapshot.doses(exerciseIDs: Set(snapshot.routines.flatMap(\.exerciseIDs)))
        didSave = false
    }

    public func confirm() async {
        guard canConfirm, let intent, let snapshot else { return }
        await save(intent, expected: snapshot.profile.strengthMaintenance, validateSnapshot: true,
                   retryAction: .save(intent, expected: snapshot.profile.strengthMaintenance, validateSnapshot: true))
    }

    public func finish() async {
        guard let snapshot, !isSaving else { return }
        await save(nil, expected: snapshot.profile.strengthMaintenance, validateSnapshot: false,
                   retryAction: .save(nil, expected: snapshot.profile.strengthMaintenance, validateSnapshot: false))
    }

    public func undo() async {
        guard canUndo, !isSaving else { return }
        let previous = undoIntent
        await save(previous, expected: savedIntent, validateSnapshot: false,
                   retryAction: .save(previous, expected: savedIntent, validateSnapshot: false))
        if errorMessage == nil { canUndo = false }
    }

    private func save(_ intent: StrengthMaintenanceIntent?, expected: StrengthMaintenanceIntent?,
                      validateSnapshot: Bool, retryAction failedSave: RetryAction) async {
        isSaving = true
        defer { isSaving = false }
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            let current = try await planning.snapshot()
            guard current.profile.strengthMaintenance == expected,
                  !validateSnapshot || current == snapshot else {
                errorMessage = L10n.text("The plan changed. Reload the preview before confirming.")
                retryAction = .load
                await attempt.finish(.failed(reason: .conflict))
                return
            }
            var updated = current.profile
            updated.strengthMaintenance = intent
            try await profiles.updateProfile { stored in
                guard stored.strengthMaintenance == expected,
                      !validateSnapshot || stored == current.profile else { throw SaveError.stale }
                stored.strengthMaintenance = intent
            }
            undoIntent = current.profile.strengthMaintenance
            savedIntent = intent
            canUndo = true
            didSave = true
            snapshot = current.replacingProfile(updated)
            errorMessage = nil
            retryAction = nil
            await attempt.finish(.succeeded)
        } catch SaveError.stale {
            await attempt.finish(.failed(reason: .conflict))
            errorMessage = L10n.text("The plan changed. Reload the preview before confirming.")
            retryAction = .load
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not save your plan. Try again.")
            retryAction = failedSave
        }
    }
}
