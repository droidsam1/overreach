import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// Read-only follow-up. Coverage and execution context must be confirmed by the athlete.
@MainActor
@Observable
public final class VolumeTrialReviewModel {
    public struct Reference: Identifiable, Hashable {
        public let load: Double
        public let effort: Double
        public var id: String { "\(load):\(effort)" }
    }

    public private(set) var window: VolumeTrialReview.Window?
    public private(set) var exerciseName: String?
    public private(set) var references: [Reference] = []
    public var reference: Reference?
    public var confirmsCoverage = false
    public var confirmsContext = false
    public private(set) var failed = false
    public private(set) var loading = false
    public private(set) var contextPartial = false
    public private(set) var runningPartial = false
    public private(set) var baselineKm: Double?
    public private(set) var trialKm: Double?
    public private(set) var baselineSleep: Double?
    public private(set) var trialSleep: Double?
    public var runningIncreased: Bool {
        guard !runningPartial, let baselineKm, let trialKm else { return false }
        return trialKm > baselineKm
    }
    private var trial: VolumeTrial?
    private var blocks: [TrainingBlock] = []
    private var sessions: [StrengthSession] = []
    private var exercises: [UUID: Exercise] = [:]
    private let profiles: any ProfileRepository
    private let workouts: any WorkoutRepository
    private let exerciseStore: any ExerciseRepository
    private let sources: [any MetricsSource]
    private let runChoices: [RunMatchPair: RunMatchChoice]
    private let diagnostics: any DiagnosticSink
    private let clock: @Sendable () -> Date
    private let calendar: Calendar

    public init(profiles: any ProfileRepository, workouts: any WorkoutRepository,
                exercises: any ExerciseRepository, sources: [any MetricsSource],
                clock: @escaping @Sendable () -> Date, calendar: Calendar,
                runChoices: [RunMatchPair: RunMatchChoice] = [:],
                diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal()) {
        self.profiles = profiles
        self.workouts = workouts
        exerciseStore = exercises
        self.sources = sources
        self.runChoices = runChoices
        self.diagnostics = diagnostics
        self.clock = clock
        self.calendar = calendar
    }

    public var reading: VolumeTrialReview.Reading? {
        guard let trial, !failed else { return nil }
        return VolumeTrialReview.evaluate(
            trial, blocks: blocks, sessions: sessions, exercises: exercises,
            match: reference.map { .init(loadKg: $0.load, effort: $0.effort...$0.effort) },
            confirmsCoverage: confirmsCoverage, confirmsContext: confirmsContext, now: clock(), calendar: calendar
        )
    }

    public func load() async {
        let attempt = DiagnosticAttempt(.planLoad, sink: diagnostics)
        loading = true
        defer { loading = false }
        reset()
        do {
            let profile = try await profiles.profile()
            guard let saved = profile.volumeTrial,
                  let period = VolumeTrialReview.window(saved, calendar: calendar),
                  clock() >= period.end else {
                await attempt.finish(.empty)
                return
            }
            let history = try await workouts.completeSessions(from: period.baseline, to: period.end)
            let catalog = try await exerciseStore.allExercises()
            trial = saved
            blocks = profile.declaredBlocks
            sessions = history
            exercises = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            exerciseName = exercises[period.exercise]?.displayName
            let baseline = history.filter { $0.startedAt < period.start }
            let sets = StrengthPerformance.recordedSets(in: baseline, through: clock())
            references = Set(sets.compactMap { set -> Reference? in
                guard set.exerciseID == period.exercise, set.source == .app, set.kind != .dropSet,
                      set.isComparableForProgression, let effort = set.rpe,
                      (1...10).contains(effort) else { return nil }
                return Reference(load: set.weightKg, effort: effort)
            }).sorted { ($0.load, $0.effort) < ($1.load, $1.effort) }
            window = period
            await loadContext(for: period)
            await attempt.finish(contextPartial ? .partial : .succeeded)
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            failed = true
            trial = nil
        }
    }

    private func reset() {
        failed = false
        contextPartial = false
        runningPartial = false
        trial = nil
        blocks = []
        sessions = []
        exercises = [:]
        exerciseName = nil
        window = nil
        reference = nil
        references = []
        confirmsCoverage = false
        confirmsContext = false
        baselineKm = nil
        trialKm = nil
        baselineSleep = nil
        trialSleep = nil
    }

    private func loadContext(for period: VolumeTrialReview.Window) async {
        let reader = SourceReader(sources: sources)
        let runs = await reader.runOriginals(from: period.baseline, to: period.end)
        let resolution = RunDeduplication.resolve(runs.value, choices: runChoices)
        runningPartial = runs.failed || resolution.candidates.contains { !$0.isSeparate }
        contextPartial = runningPartial
        if runs.didRead {
            func distance(_ start: Date, _ end: Date) -> Double? {
                let activities = resolution.activities(for: .derivedContribution)
                let values = activities.filter { $0.startedAt >= start && $0.startedAt < end }
                    .map(\.distanceMeters)
                guard !values.isEmpty, values.allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
                return values.reduce(0, +) / 1000
            }
            baselineKm = distance(period.baseline, period.start)
            trialKm = distance(period.start, period.end)
        }
        let firstDay = CalendarDay(period.baseline, calendar: calendar)
        let lastDay = CalendarDay(period.end.addingTimeInterval(-1), calendar: calendar)
        let metrics = await reader.readDailyMetrics(in: firstDay...lastDay)
        contextPartial = contextPartial || metrics.failed
        if metrics.didRead {
            let split = CalendarDay(period.start, calendar: calendar)
            func sleep(_ days: [DailyMetrics]) -> Double? {
                let values = days.compactMap(\.sleepSeconds).filter { $0.isFinite && $0 > 0 }
                return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) / 3600
            }
            baselineSleep = sleep(metrics.value.filter { $0.day < split })
            trialSleep = sleep(metrics.value.filter { $0.day >= split })
        }
    }
}

extension PlanModel {
    public var hasFinishedVolumeTrial: Bool {
        guard let trial = profile.volumeTrial, let window = VolumeTrialReview.window(trial, calendar: calendar) else {
            return false
        }
        return clock() >= window.end
    }

    public func volumeTrialReviewModel() -> VolumeTrialReviewModel {
        VolumeTrialReviewModel(profiles: profiles, workouts: workouts, exercises: exercises, sources: runSources,
                               clock: clock, calendar: calendar, runChoices: activityMatchChoices().runs,
                               diagnostics: diagnostics)
    }
}
