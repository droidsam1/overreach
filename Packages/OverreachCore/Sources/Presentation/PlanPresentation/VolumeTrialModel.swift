import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

/// An explicit, temporary set change. No routine templates or logged workouts are edited.
@MainActor
@Observable
public final class VolumeTrialModel {
    public struct Candidate: Identifiable {
        public let id: UUID
        public let name: String
        public let exercises: [Option<UUID>]
    }

    public private(set) var candidates: [Candidate] = []
    public var routineID: UUID? { didSet { invalidate() } }
    public var exerciseID: UUID? { didSet { invalidate() } }
    public var delta = -1 { didSet { invalidate() } }
    public var duration = 1 { didSet { invalidate() } }
    public private(set) var preview: VolumeTrialPlanner.Preview?
    public private(set) var message: String?
    public private(set) var canUndo = false
    public private(set) var busy = false
    private var block: TrainingBlock?
    private var blockEnd: CalendarDay?
    private var routines: [Routine] = []
    private var exercises: [UUID: Exercise] = [:]
    private var settings: [UUID: ProgressionSettings] = [:]
    private var maintenance: StrengthMaintenanceIntent?
    private var activeTrial: VolumeTrial?
    private var sessions: [StrengthSession] = []
    private let workouts: (any WorkoutRepository)?
    private let profiles: any ProfileRepository
    private let routineStore: any RoutineRepository
    private let exerciseStore: any ExerciseRepository
    private let progression: any ProgressionSettingsRepository
    private let clock: @Sendable () -> Date
    private let calendar: Calendar
    private let diagnostics: any DiagnosticSink

    public init(profiles: any ProfileRepository, routines: any RoutineRepository,
                exercises: any ExerciseRepository, progression: any ProgressionSettingsRepository,
                clock: @escaping @Sendable () -> Date, calendar: Calendar,
                workouts: (any WorkoutRepository)? = nil,
                diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal()) {
        self.workouts = workouts
        self.profiles = profiles
        routineStore = routines
        exerciseStore = exercises
        self.progression = progression
        self.clock = clock
        self.calendar = calendar
        self.diagnostics = diagnostics
    }

    private func invalidate() {
        preview = nil
        message = nil
    }

    public func lines(for week: VolumeTrialPlanner.Week) -> [String] {
        week.after.fractionalSets.keys.sorted { $0.rawValue < $1.rawValue }.compactMap { muscle in
            let before = week.before.fractionalSets[muscle] ?? 0
            let after = week.after.fractionalSets[muscle] ?? 0
            guard before != after else { return nil }
            return L10n.format("{1}: {2} to {3}", muscle.displayName, before.formatted(), after.formatted())
        }
    }

    public func cancelPreview() { invalidate() }

    private var today: CalendarDay { CalendarDay(clock(), calendar: calendar) }

    public func load() async {
        let attempt = DiagnosticAttempt(.planLoad, sink: diagnostics)
        do {
            let profile = try await profiles.profile()
            let day = today
            block = PlanSchedule.runningBlock(profile.declaredBlocks, today: day, calendar: calendar)
            if let block {
                blockEnd = PlanSchedule.effectiveEnd(of: block, among: profile.declaredBlocks, calendar: calendar)
            } else {
                blockEnd = nil
            }
            maintenance = profile.strengthMaintenance
            activeTrial = profile.volumeTrial
            canUndo = profile.volumeTrial?.installed(in: profile.declaredBlocks, on: day, calendar: calendar) ?? false
            routines = try await routineStore.allRoutines()
            let catalog = try await exerciseStore.allExercises()
            exercises = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            settings = try await progression.allProgressionSettings()
            if let workouts {
                let now = clock()
                sessions = try await workouts.completeSessions(
                    from: now.addingTimeInterval(-ProgressionTargets.historyWindow), to: now
                )
            }
            let eligible = routines.filter {
                block?.routineIDs.contains($0.id) == true && $0.effectiveKind == .strength
            }
            candidates = eligible.map { routine in
                Candidate(id: routine.id, name: routine.name, exercises: routine.exerciseIDs.compactMap { id in
                    exercises[id].map { Option(value: id, name: $0.displayName) }
                })
            }
            await attempt.finish(.succeeded)
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            block = nil
            candidates = []
            message = L10n.text("Could not read the current plan. Try again.")
        }
    }

    public var exerciseOptions: [Option<UUID>] { candidates.first { $0.id == routineID }?.exercises ?? [] }

    public func makePreview() {
        invalidate()
        guard let block, let routineID, let exerciseID, (1...4).contains(duration) else { return }
        let days = calendar.dateComponents(
            [.day], from: block.start.startDate(in: calendar), to: today.startDate(in: calendar)
        ).day ?? 0
        let first = max(1, days / 7 + 2)
        preview = VolumeTrialPlanner.preview(
            block: block, routines: routines, exercises: exercises, settings: settings, maintenance: maintenance,
            routineID: routineID, exerciseID: exerciseID, delta: delta, weeks: first...(first + duration - 1),
            today: today, calendar: calendar, sessions: sessions
        )
        if let proposed = preview, blockEnd.map({ proposed.end <= $0 }) != true { preview = nil }
        if preview == nil { message = L10n.text("This change cannot be applied safely to the selected weeks.") }
    }

    public func confirm() async {
        guard let proposed = preview, !busy else { return }
        busy = true
        defer { busy = false }
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            // Recompute against current templates and settings before committing.
            await load()
            makePreview()
            guard let fresh = preview, fresh.trial == proposed.trial, fresh.block == proposed.block,
                  fresh.weeks.map(\.before) == proposed.weeks.map(\.before),
                  fresh.weeks.map(\.after) == proposed.weeks.map(\.after) else {
                await attempt.finish(.failed(reason: .conflict))
                message = L10n.text("The plan changed. Review the change again.")
                return
            }
            let day = today
            let calendar = calendar
            try await profiles.updateProfile { profile in
                try VolumeTrialPlanner.apply(fresh, to: &profile, today: day, calendar: calendar)
            }
            await attempt.finish(.succeeded)
            preview = nil
            await load()
            message = L10n.text("Temporary set change saved.")
        } catch VolumeTrialPlanner.Conflict.changed {
            await attempt.finish(.failed(reason: .conflict))
            message = L10n.text("The plan changed. Review the change again.")
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            message = L10n.text("Could not save your plan. Try again.")
        }
    }

    public func undo() async {
        guard !busy, let displayed = activeTrial else { return }
        busy = true
        defer { busy = false }
        let day = today
        let calendar = calendar
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            try await profiles.updateProfile { profile in
                guard profile.volumeTrial == displayed else { throw VolumeTrialPlanner.Conflict.changed }
                displayed.undo(in: &profile.declaredBlocks, today: day, calendar: calendar)
                // Retain the trial for an inconclusive follow-up after undo.
            }
            await attempt.finish(.succeeded)
            preview = nil
            await load()
            message = L10n.text("Temporary set change undone.")
        } catch VolumeTrialPlanner.Conflict.changed {
            await attempt.finish(.failed(reason: .conflict))
            await load()
            message = L10n.text("The plan changed. Review the change again.")
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            message = L10n.text("Could not save your plan. Try again.")
        }
    }
}

extension PlanModel {
    public func volumeTrialModel() -> VolumeTrialModel? {
        guard let routines else { return nil }
        return VolumeTrialModel(profiles: profiles, routines: routines, exercises: exercises, progression: progression,
                                clock: clock, calendar: calendar, workouts: workouts, diagnostics: diagnostics)
    }
}
