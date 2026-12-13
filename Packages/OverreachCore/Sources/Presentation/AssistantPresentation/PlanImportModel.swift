import AIExchange
import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// Brings an AI reply back (ADR-0017): reads an `overreach.plan` message from pasted text or a file, previews the
/// routines and exercise settings it would change, and saves them only when the user confirms.
@MainActor
@Observable
public final class PlanImportModel {
    public static let maximumFileBytes = 1_048_576
    public static let clipboardBannerPreferenceKey = "replyImportBannerEnabled"
    public static let intentSymbols = ["doc.on.clipboard", "doc"]
    public static let defaultPlanExtension = "overreach"
    public static let correctionAssistantURLs = ["https://chatgpt.com", "https://claude.ai"]
    public static let clipboardIntentKind = "clipboard"
    public static let fileIntentKind = "file"
    public static let pendingIntentKindKey = "pendingPlanImportKind"
    public static let pendingIntentFilePathKey = "pendingShortcutPlanPath"
    public static let pendingIntentFilename = "overreach-shortcut-plan.json"
    public static let clipboardIntentKind = "clipboard"
    public static let fileIntentKind = "file"
    public static let pendingIntentKindKey = "pendingPlanImportKind"
    public static let pendingIntentFilePathKey = "pendingShortcutPlanPath"
    public static let intentSymbols = ["doc.on.clipboard", "doc"]
    public struct RoutineRow: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let name: String
        /// "Strength · Bench Press, Row".
        public let detail: String
        public let isUpdate: Bool
    }

    public struct SettingsRow: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let exercise: String
        /// "Strength · 4 × 4 @ RPE 8 · +2.5 kg · main lift".
        public let detail: String
        public let isUpdate: Bool
    }

    public struct BlockRow: Identifiable, Hashable, Sendable {
        public let id: Int
        /// "Strength"
        public let name: String
        /// "6 weeks from 4 Jan 2027 · Upper A, Lower A".
        public let detail: String
        public let action: ChangeAction
    }

    /// What confirming does to a row: adds it, changes it, removes it or leaves it as it is.
    public enum ChangeAction: Hashable, Sendable { case add, update, remove, keep }

    public struct GoalRow: Hashable, Sendable {
        /// "Hybrid (with running)"
        public let title: String
        /// "Strength first · Run 5 km without pain".
        public let detail: String
        public let isUpdate: Bool
    }

    public struct RunRow: Identifiable, Hashable, Sendable {
        public let id: UUID
        /// "Wed 6 Jan 2027"
        public let day: String
        /// "Easy · 20 min · 4 × 3 min, 90 s recovery".
        public let detail: String
        public let action: ChangeAction
    }

    public struct Preview: Hashable, Sendable {
        public let routines: [RoutineRow]
        public let settings: [SettingsRow]
        /// The blocks after confirming that have not ended, in order, each marked; then the blocks it removes.
        public let blocks: [BlockRow]
        public let goal: GoalRow?
        /// Planned runs from today on after confirming, by day, each marked; removed runs among them.
        public let runs: [RunRow]
        /// The plan merges with what is planned instead of replacing it.
        public let extendsPlan: Bool
        /// How the answer combines with the current plan: "Replaces your plan from 23 Nov 2026 …".
        public let modeText: String?
        /// Counts of new, changed, removed and unchanged blocks and runs.
        public let summary: [String]

        /// Why it cannot be imported, in the user's language.
        public let issues: [String]
        /// Parts of the answer the app leaves out ("Ignored: routines[0].reps"). They do not block the import.
        public let warnings: [String]
        /// The issues and warnings as a message for the AI, to paste back into the chat.
        public let correction: String?
        public let canImport: Bool
    }

    public private(set) var preview: Preview?
    /// "Imported 2 routines and 3 exercise settings."
    public private(set) var resultMessage: String?
    public private(set) var errorMessage: String?
    /// The format, an example and the rules, for the user to paste into the chat.
    public let formatGuide = PlanMessage.formatGuide

    /// Drives the preview sheet; dismissing it cancels the import.
    public var isShowingPreview: Bool {
        get { preview != nil }
        set { if !newValue { cancel() } }
    }

    private var pending: PlanImport?
    private var outcome: PlanOutcome?
    private let exercises: any ExerciseRepository
    private let routines: any RoutineRepository
    private let progression: any ProgressionSettingsRepository
    private let profiles: (any ProfileRepository)?
    /// Where recorded runs come from, for the single-session ceiling of imported runs.
    private let runSources: [any MetricsSource]
    private let backup: (any BackupService)?
    private let clock: @Sendable () -> Date
    private let calendar: Calendar
    var format: Format

    /// - Parameter profiles: where a plan's blocks are saved. Without it, plans with blocks cannot be imported.
    public init(
        exercises: any ExerciseRepository,
        routines: any RoutineRepository,
        progression: any ProgressionSettingsRepository,
        profiles: (any ProfileRepository)? = nil,
        runSources: [any MetricsSource] = [],
        backup: (any BackupService)? = nil,
        clock: @escaping @Sendable () -> Date = { Date() },
        calendar: Calendar = .current,
        format: Format = Format()
    ) {
        self.exercises = exercises
        self.routines = routines
        self.progression = progression
        self.profiles = profiles
        self.runSources = runSources
        self.backup = backup
        self.clock = clock
        self.calendar = calendar
        self.format = format
    }

    /// Reads pasted text (the AI's whole answer is fine).
    public func read(text: String) async {
        resultMessage = nil
        errorMessage = nil
        var planned: PlanImport
        let profile = try? await profiles?.profile()
        switch PlanMessageReader.read(text) {
        case let .failure(failure):
            planned = PlanImporter.failed(failure)
        case let .success(message):
            do {
                planned = PlanImporter.plan(
                    message,
                    exercises: try await exercises.allExercises(),
                    routines: try await routines.allRoutines(),
                    settings: try await progression.allProgressionSettings(),
                    profile: profile,
                    recentRuns: await recentRuns(),
                    today: CalendarDay(clock(), calendar: calendar),
                    calendar: calendar
                )
                exerciseNames = Dictionary(
                    (try await exercises.allExercises()).map { ($0.id, $0.displayName) },
                    uniquingKeysWith: { first, _ in first }
                )
                routineNames = Dictionary(
                    (try await routines.allRoutines()).map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first }
                ).merging(planned.routines.map { ($0.routine.id, $0.routine.name) }) { _, new in new }
            } catch {
                errorMessage = L10n.text("Could not read your exercises and routines. Try again.")
                return
            }
        }
        if !planned.blocks.isEmpty, profiles == nil {
            planned.issues.append(.invalidValue(field: "blocks", value: "present", expected: "no blocks"))
        }
        if planned.goal != nil || !planned.runs.isEmpty, profiles == nil {
            planned.issues.append(.invalidValue(field: "goal", value: "present", expected: "no goal or runs"))
        }
        if let profile { format.weightUnit = profile.weightUnit }
        pending = planned
        outcome = planned.outcome(over: profile, today: CalendarDay(clock(), calendar: calendar), calendar: calendar)
        preview = makePreview(planned)
    }

    /// Reads clipboard text only in response to an explicit paste or Shortcut action.
    public func readClipboard(_ text: String?) async {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            await read(text: "")
            return
        }
        await read(text: text)
    }

    public static func isPlanText(_ text: String) -> Bool {
        if case .success = PlanMessageReader.read(text) { return true }
        return false
    }

    /// Recorded runs of the last 30 days from every source, Garmin runs without a planned entry included.
    private func recentRuns() async -> [RunActivity] {
        guard !runSources.isEmpty else { return [] }
        let now = clock()
        let start = now.addingTimeInterval(-Double(SessionCeiling.Settings().historyDays) * 86_400)
        return await SourceReader(sources: runSources).readRuns(from: start, to: now).activities
    }

    /// Reads what a paste button delivers.
    public func read(pasted texts: [String]) async {
        await read(text: texts.joined(separator: "\n"))
    }

    public func read(fileData: Data) async {
        guard !fileData.isEmpty, fileData.count <= Self.maximumFileBytes else {
            fileCouldNotBeOpened()
            return
        }
        guard let text = String(data: fileData, encoding: .utf8) else {
            fileCouldNotBeOpened()
            return
        }
        await read(text: text)
    }

    /// Reads an opened document only when its extension and JSON header identify it as an Overreach plan.
    public func read(fileData: Data, filenameExtension: String) async -> Bool {
        let ext = filenameExtension.lowercased()
        guard ["overreach", "json", "txt"].contains(ext), !fileData.isEmpty,
              fileData.count <= Self.maximumFileBytes,
              let text = String(data: fileData, encoding: .utf8),
              Self.isPlanDocument(text, filenameExtension: ext) else { return false }
        await read(text: text)
        return true
    }

    public static func isPlanDocument(_ text: String, filenameExtension: String) -> Bool {
        guard ["overreach", "json", "txt"].contains(filenameExtension.lowercased()),
              let data = text.data(using: .utf8), data.count <= maximumFileBytes else { return false }
        if filenameExtension.lowercased() == "overreach" { return true }
        struct Header: Decodable { let format: String? }
        guard let header = try? JSONDecoder().decode(Header.self, from: data),
              let format = header.format else { return false }
        return format.hasPrefix("overreach.")
    }

    public func fileCouldNotBeOpened() {
        errorMessage = L10n.text("Could not open that file.")
    }

    /// Saves the previewed changes. Returns `false` if there was nothing valid to save or saving failed.
    @discardableResult
    public func confirm() async -> Bool {
        guard let pending, pending.canImport else { return false }
        do {
            for change in pending.routines {
                try await routines.save(change.routine)
            }
            for change in pending.settings {
                try await progression.save(change.settings, for: change.exercise.id)
            }
            let changesProfile = !pending.blocks.isEmpty || pending.goal != nil || !pending.runs.isEmpty
            if changesProfile, let profiles {
                var profile = try await profiles.profile()
                profile.declaredBlocks = pending.applying(to: profile.declaredBlocks)
                profile.goal = pending.applying(to: profile.goal)
                try await profiles.save(profile)
            }
        } catch {
            errorMessage = L10n.text("Could not save everything. Import the answer again to finish.")
            return false
        }
        await backup?.backUpIfConfigured(now: clock())
        resultMessage = pending.goal != nil || !pending.runs.isEmpty
            ? L10n.format(
                "Imported {1} routines, {2} exercise settings, {3} blocks, {4} run changes and your goal.",
                pending.routines.count, pending.settings.count, pending.blocks.count, pending.runs.count
            )
            : pending.blocks.isEmpty
            ? L10n.format(
                "Imported {1} routines and {2} exercise settings.", pending.routines.count, pending.settings.count
            )
            : L10n.format(
                "Imported {1} routines, {2} exercise settings and a plan of {3} blocks.",
                pending.routines.count, pending.settings.count, pending.blocks.count
            )
        cancel()
        return true
    }

    public func cancel() {
        pending = nil
        outcome = nil
        preview = nil
    }

    /// When the previewed plan is not what the athlete wanted: their note, the resulting plan and what it removes,
    /// asking the AI for the whole plan again in `replace` mode. English, to paste into the chat.
    public func revisionPrompt(note: String) -> String? {
        guard let pending, let outcome, !pending.blocks.isEmpty || !pending.runs.isEmpty else { return nil }
        return PlanImporter.revisionPrompt(note: note, outcome: outcome, routineNames: routineNames,
                                           exerciseNames: exerciseNames, extendsPlan: pending.extendsPlan)
    }

    // MARK: - Texts

    private func makePreview(_ planned: PlanImport) -> Preview {
        Preview(
            routines: planned.routines.map { change in
                let names = change.exercises.map { exercise in
                    if let hold = change.routine.hold(for: exercise.id) {
                        return "\(exercise.displayName) (\(hold.sets) × \(hold.seconds) s)"
                    }
                    guard let prescription = change.routine.prescriptionDetails(for: exercise.id) else {
                        return exercise.displayName
                    }
                    var detail = scheme(prescription.scheme)
                    if let rest = prescription.restSeconds {
                        detail += " · " + L10n.format("rest {1}", format.minutesAndSeconds(rest))
                    }
                    return "\(exercise.displayName) (\(detail))"
                }.joined(separator: ", ")
                return RoutineRow(
                    id: change.routine.id,
                    name: change.routine.name,
                    detail: [kindName(change.routine.kind), change.routine.focus?.displayName, names]
                        .compactMap { $0 }.joined(separator: " · "),
                    isUpdate: change.isUpdate
                )
            },
            settings: planned.settings.map { change in
                SettingsRow(id: change.exercise.id, exercise: change.exercise.displayName,
                            detail: detail(of: change.settings), isUpdate: change.isUpdate)
            },
            blocks: (outcome?.blocks ?? []).enumerated().map { index, entry in
                BlockRow(id: index, name: entry.block.name ?? entry.block.focus.displayName,
                         detail: detail(of: entry.block), action: action(entry.change))
            },
            goal: planned.goal.map(goalRow),
            runs: (outcome?.runs ?? []).map(runRow),
            extendsPlan: planned.extendsPlan,
            modeText: modeText(planned),
            summary: summary(),
            issues: planned.issues.map(text),
            warnings: planned.warnings.map(text),
            correction: planned.issues.isEmpty && planned.warnings.isEmpty
                ? nil : PlanImporter.correctionPrompt(for: planned.issues, warnings: planned.warnings),
            canImport: planned.canImport
        )
    }

    /// Names of the routines a block can rotate through: the app's and the plan's.
    private var routineNames: [UUID: String] = [:]
    /// Names of the catalog's exercises, for a goal's priority lifts.
    private var exerciseNames: [UUID: String] = [:]

    func date(_ day: CalendarDay, weekday: Bool = false) -> String {
        let style = Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
        let date = day.startDate(in: calendar)
        return weekday
            ? date.formatted(style.weekday(.abbreviated).day().month(.abbreviated).year())
            : date.formatted(style.day().month(.abbreviated).year())
    }

    private func goalRow(_ change: PlanImport.GoalChange) -> GoalRow {
        var parts: [String] = []
        if change.kind == .hybrid, let priority = change.priority { parts.append(priority.displayName) }
        if let running = change.running { parts.append(running.displayName(format: format)) }
        if let target = change.targetDate { parts.append(L10n.format("by {1}", date(target))) }
        if let lifts = change.priorityLifts, !lifts.isEmpty {
            parts.append(lifts.compactMap { exerciseNames[$0] }.joined(separator: ", "))
        }
        return GoalRow(title: change.kind.displayName, detail: parts.joined(separator: " · "),
                       isUpdate: change.isUpdate)
    }

    private func runRow(_ entry: PlanOutcome.RunEntry) -> RunRow {
        let run = entry.run
        var parts = [run.displayName(format: format)]
        if let prescription = run.prescription, prescription.structureText(format: format) == nil,
           let repetitions = prescription.repetitions {
            var detail = "\(repetitions) ×"
            if let recovery = prescription.recoverySeconds {
                detail += " · " + L10n.format("recovery {1}", format.minutesAndSeconds(recovery))
            }
            parts.append(detail)
        }
        return RunRow(id: run.id, day: date(run.day, weekday: true), detail: parts.joined(separator: " · "),
                      action: action(entry.change))
    }

    private func action(_ change: PlanOutcome.Change) -> ChangeAction {
        switch change {
        case .add: .add
        case .update: .update
        case .remove: .remove
        case .keep: .keep
        }
    }

    private func modeText(_ planned: PlanImport) -> String? {
        if planned.extendsPlan {
            return planned.blocks.isEmpty && planned.runs.isEmpty
                ? nil : L10n.text("Adds to your plan. Blocks and runs the answer does not mention stay as they are.")
        }
        guard let start = [planned.blocks.first?.start, planned.runs.map(\.run.day).min()].compactMap({ $0 }).min()
        else { return nil }
        return L10n.format("Replaces your plan from {1}: from that day on, it is the plan below.", date(start))
    }

    private func summary() -> [String] {
        guard let outcome else { return [] }
        let added = outcome.count(of: .add), changed = outcome.count(of: .update)
        let removed = outcome.count(of: .remove), kept = outcome.count(of: .keep)
        guard outcome.hasChanges else {
            return outcome.blocks.isEmpty && outcome.runs.isEmpty
                ? [] : [L10n.text("No changes to your blocks or runs.")]
        }
        var lines: [String] = []
        if !outcome.blocks.isEmpty {
            lines.append(L10n.format("Blocks: {1} new, {2} changed, {3} removed, {4} unchanged",
                                     added.blocks, changed.blocks, removed.blocks, kept.blocks))
        }
        if !outcome.runs.isEmpty {
            lines.append(L10n.format("Runs: {1} new, {2} changed, {3} removed, {4} unchanged",
                                     added.runs, changed.runs, removed.runs, kept.runs))
        }
        return lines
    }

    private func detail(of block: TrainingBlock) -> String {
        let start = date(block.start)
        var parts = [block.plannedWeeks.map { L10n.format("{1} weeks from {2}", $0, start) }
            ?? L10n.format("From {1}", start)]
        if block.isStrengthRest {
            parts.append(L10n.text("No strength sessions"))
        } else if !block.routineIDs.isEmpty {
            parts.append(sessionsText(block))
        }
        if block.name != nil {
            parts.insert(block.focus.displayName, at: 0)
        }
        let names = block.routineIDs.compactMap { routineNames[$0] }
        if !names.isEmpty {
            parts.append(names.joined(separator: ", "))
        }
        let extras = block.optionalRoutineIDs.compactMap { routineNames[$0] }
        if !extras.isEmpty {
            parts.append(L10n.format("Optional: {1}", extras.joined(separator: ", ")))
        }
        if !block.weekAdjustments.isEmpty {
            let weeks = block.weekAdjustments.map(\.week).sorted().map(String.init).joined(separator: ", ")
            parts.append(L10n.format("Adjusted weeks: {1}", weeks))
        }
        for week in block.weekAdjustments {
            for variant in week.routineVariants ?? [] {
                parts.append(variantPreview(variant, week: week.week))
            }
        }
        parts += (block.strengthWindows ?? []).map { strengthWindow($0, starting: block.start) }
        return parts.joined(separator: " · ")
    }

    private func variantPreview(_ variant: TrainingBlock.RoutineVariant, week: Int) -> String {
        let reason: String = switch variant.reason {
        case .deload: L10n.text("Deload")
        case .returnAfterDeload: L10n.text("Return after deload")
        case .returnAfterBreak: L10n.text("Return after break")
        }
        let changes = variant.exercises.map { row in
            var targets: [String] = []
            if row.omitted == true { targets.append(L10n.text("Omitted")) }
            if let count = row.workingSets { targets.append(L10n.format("{1} sets", count)) }
            if let reps = row.reps { targets.append(L10n.format("{1} reps", reps)) }
            if let rpe = row.targetRPE { targets.append(L10n.format("RPE {1}", format.number(rpe))) }
            return (exerciseNames[row.exerciseID] ?? "") + ": " + targets.joined(separator: ", ")
        }.joined(separator: "; ")
        return L10n.format("Week {1} · {2} · {3}: {4}", week,
                           routineNames[variant.routineID] ?? "", reason, changes)
    }

    private func strengthWindow(_ window: TrainingBlock.StrengthWindow, starting start: CalendarDay) -> String {
        let name = routineNames[window.routineID] ?? L10n.text("Scheduled routine unavailable")
        if let week = window.week {
            let first = start.adding(days: (week - 1) * 7 + window.startDay, calendar: calendar)
            let last = start.adding(days: (week - 1) * 7 + window.endDay, calendar: calendar)
            return L10n.format("{1}, session {2}, eligible {3}–{4}",
                               name, window.occurrence, date(first), date(last))
        }
        return L10n.format("{1}, session {2}, days {3}–{4} of each block week",
                           name, window.occurrence, window.startDay + 1, window.endDay + 1)
    }

    private func sessionsText(_ block: TrainingBlock) -> String {
        let target = block.plannedSessionsPerWeek
        let low = block.requiredSessionsPerWeek
        let high = max(target, block.maxSessionsPerWeek ?? target)
        if low != target || high != target {
            return L10n.format("{1} to {2} sessions per week, aiming for {3}", low, high, target)
        }
        return target == 1 ? L10n.text("1 session per week") : L10n.format("{1} sessions per week", target)
    }

    private func kindName(_ kind: Routine.Kind?) -> String? {
        switch kind {
        case .skill: L10n.text("Skill")
        case .mobility: L10n.text("Mobility")
        case .strength, nil: nil
        }
    }

    private func detail(of settings: ProgressionSettings) -> String {
        var parts: [String] = []
        if let focus = settings.focus {
            parts.append(focus.displayName)
        }
        parts.append(scheme(settings.scheme))
        if settings.incrementKg > 0 {
            parts.append("+" + format.weight(settings.incrementKg))
        }
        if settings.isMainLift {
            parts.append(L10n.text("main lift"))
        }
        return parts.joined(separator: " · ")
    }

    private func scheme(_ scheme: ProgressionScheme) -> String {
        switch scheme {
        case let .doubleProgression(sets, minReps, maxReps, rpe):
            "\(sets) × \(minReps)–\(maxReps) @ RPE \(format.number(rpe))"
        case let .linearLoad(sets, reps, rpe), let .rpeBased(sets, reps, rpe):
            "\(sets) × \(reps) @ RPE \(format.number(rpe))"
        case let .repCycle(sets, blocks, rpe):
            "\(sets) × \(blocks.map(String.init).joined(separator: "/")) @ RPE \(format.number(rpe))"
        }
    }
}
