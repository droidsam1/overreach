import Domain
import Foundation

/// The context's records as domain values, so the analysis runs the same Core rules as the app (ADR-0055) instead of
/// re-implementing them over JSON. Identifiers are derived from the context, so the same file gives the same result.
struct AthleteAnalysisRecords {
    struct Session {
        let value: StrengthSession
        let day: CalendarDay
        let source: String
        let watchMatched: Bool
    }

    struct Run {
        let value: RunActivity
        let day: CalendarDay
        let pain: ContextPack.RunPain?
    }

    struct Recording {
        let value: RecordedStrengthActivity
        let day: CalendarDay
    }

    /// Exercises with known muscles, by id; a session can name others, which stay unmapped.
    let exercises: [UUID: Exercise]
    let exerciseNames: [UUID: String]
    let sessions: [Session]
    let runs: [Run]
    let duplicateRuns: [CalendarDay]
    /// Watch recordings that match no logged session, after removing copies of the same recording.
    let unmatchedRecordings: [Recording]

    init(_ pack: ContextPack, calendar: Calendar) {
        var exercises: [UUID: Exercise] = [:]
        var names: [UUID: String] = [:]
        for info in pack.exercises {
            let exercise = Self.exercise(info)
            exercises[exercise.id] = exercise
            names[exercise.id] = info.name
        }
        let sessions = pack.sessions.map { shared in
            let session = Self.session(shared)
            for entry in shared.exercises { names[Self.exerciseID(entry.exercise)] = entry.exercise }
            return Session(
                value: session, day: CalendarDay(shared.startedAt, calendar: calendar), source: shared.source,
                watchMatched: shared.watch != nil
            )
        }
        self.exercises = exercises
        exerciseNames = names
        self.sessions = sessions

        let all = pack.runs.enumerated().map { Self.run($1, index: $0) }
        let painByID = Dictionary(
            uniqueKeysWithValues: zip(all, pack.runs).compactMap { run, shared in shared.pain.map { (run.id, $0) } }
        )
        let combined = RunDeduplication.combiningSources(all)
        let kept = Set(combined.map(\.activity.id))
        let dropped = all.filter { !kept.contains($0.id) }
        let pain = Self.pain(of: combined.map(\.activity), dropped: dropped, answers: painByID)
        runs = combined.map { run in
            Run(value: run.activity, day: CalendarDay(run.activity.startedAt, calendar: calendar),
                pain: pain[run.activity.id])
        }
        duplicateRuns = dropped.map { CalendarDay($0.startedAt, calendar: calendar) }

        // A logged session absorbs a watch's copy of the same workout, as in the context builder. A session the
        // context already paired can absorb another source's copy that reached the file unpaired.
        let recordings = StrengthActivityMatching.removingDuplicates(
            (pack.strengthRecordings ?? []).enumerated().map { Self.recording($1, index: $0) }
        )
        let unmatched = StrengthActivityMatching.match(
            sessions: sessions.map(\.value), activities: recordings
        ).unmatched
        unmatchedRecordings = unmatched.map { Recording(value: $0, day: CalendarDay($0.startedAt, calendar: calendar)) }
    }

    // MARK: - Pain

    /// The answers of each kept run, including those given on a copy that deduplication dropped.
    private static func pain(
        of kept: [RunActivity], dropped: [RunActivity], answers: [String: ContextPack.RunPain]
    ) -> [String: ContextPack.RunPain] {
        var result = answers.filter { id, _ in kept.contains { $0.id == id } }
        for copy in dropped {
            guard let answer = answers[copy.id] else { continue }
            let gap = { (run: RunActivity) in abs(run.startedAt.timeIntervalSince(copy.startedAt)) }
            // The same match the app uses to find a run's pain report from another source.
            let original = kept.filter { $0.source != copy.source && RunPainReport(copy).matches($0) }
                .min { gap($0) < gap($1) }
            guard let original else { continue }
            result[original.id] = result[original.id].map { worst($0, answer) } ?? answer
        }
        return result
    }

    /// Two answers about one run, keeping the more cautious of each.
    private static func worst(_ lhs: ContextPack.RunPain, _ rhs: ContextPack.RunPain) -> ContextPack.RunPain {
        var result = lhs
        result.severityDuring = [lhs.severityDuring, rhs.severityDuring].compactMap { $0 }.max()
        result.severityAfter = [lhs.severityAfter, rhs.severityAfter].compactMap { $0 }.max()
        let settled = [lhs.settledByMorning, rhs.settledByMorning].compactMap { $0 }
        result.settledByMorning = settled.isEmpty ? nil : !settled.contains(false)
        return result
    }

    // MARK: - Conversion

    static func exerciseID(_ name: String) -> UUID { UUID.stable("overreach.analysis.exercise:\(name)") }

    private static func exercise(_ info: ContextPack.ExerciseInfo) -> Exercise {
        Exercise(
            id: exerciseID(info.name), name: info.name,
            primaryMuscles: Set(info.primaryMuscles.compactMap(MuscleGroup.init(rawValue:))),
            secondaryMuscles: Set((info.secondaryMuscles ?? []).compactMap(MuscleGroup.init(rawValue:))),
            equipment: Equipment(rawValue: info.equipment) ?? .other, isCustom: info.isCustom ?? false
        )
    }

    private static func session(_ shared: ContextPack.Session) -> StrengthSession {
        let key = "overreach.analysis.session:\(shared.id)"
        return StrengthSession(
            id: UUID(uuidString: shared.id) ?? UUID.stable(key),
            name: shared.name,
            startedAt: shared.startedAt,
            endedAt: shared.durationSeconds.map { shared.startedAt.addingTimeInterval($0) },
            entries: shared.exercises.enumerated().map { index, entry in
                ExerciseEntry(
                    id: UUID.stable("\(key):\(index)"), exerciseID: exerciseID(entry.exercise),
                    sets: entry.sets.enumerated().map { setIndex, set in
                        WorkoutSet(
                            id: UUID.stable("\(key):\(index):\(setIndex)"),
                            kind: set.kind.flatMap(SetKind.init(rawValue:)) ?? .working,
                            weightKg: set.weightKg, reps: set.reps, rpe: set.rpe,
                            durationSeconds: set.durationSeconds, distanceMeters: set.distanceMeters,
                            differentExecutionStandard: set.differentExecutionStandard
                        )
                    },
                    countsForProgression: entry.countsForProgression ?? true
                )
            },
            sessionRPE: shared.sessionRPE,
            source: DataSourceKind(rawValue: shared.source) ?? .app
        )
    }

    private static func runID(_ run: ContextPack.Run, index: Int) -> String {
        "\(run.source):\(run.startedAt.timeIntervalSince1970):\(index)"
    }

    private static func run(_ run: ContextPack.Run, index: Int) -> RunActivity {
        RunActivity(
            id: runID(run, index: index), source: DataSourceKind(rawValue: run.source) ?? .manual, name: run.name,
            startedAt: run.startedAt, durationSeconds: run.durationSeconds, distanceMeters: run.distanceMeters,
            averageHeartRate: run.averageHeartRate, maxHeartRate: run.maxHeartRate,
            elevationGainMeters: run.elevationGainMeters, elevationLossMeters: run.elevationLossMeters,
            trainingLoad: run.trainingLoad,
            aerobicTrainingEffect: run.aerobicTrainingEffect, anaerobicTrainingEffect: run.anaerobicTrainingEffect,
            lapCount: run.lapCount, movingDurationSeconds: run.movingDurationSeconds,
            runWalk: run.runWalk.map { split in
                RunWalkSplits(running: split.running.map(part), walking: split.walking.map(part),
                              standing: split.standing.map(part))
            },
            elapsedSeconds: run.elapsedSeconds,
            kind: run.kind.flatMap(RunActivity.Kind.init(rawValue:)),
            isTimeTrial: run.isTimeTrial
        )
    }

    private static func part(_ part: ContextPack.RunWalkPart) -> RunWalkSplits.Part {
        .init(distanceMeters: part.distanceMeters, durationSeconds: part.durationSeconds, segments: part.segments,
              longestSegmentMeters: part.longestSegmentMeters, averageCadence: part.averageCadence)
    }

    private static func recording(_ recording: ContextPack.StrengthRecording, index: Int) -> RecordedStrengthActivity {
        RecordedStrengthActivity(
            id: "\(recording.source):\(recording.startedAt.timeIntervalSince1970):\(index)",
            source: DataSourceKind(rawValue: recording.source) ?? .manual, startedAt: recording.startedAt,
            durationSeconds: recording.durationSeconds
        )
    }

    /// A declared block as a domain block, so its weekly requirement and end come from the same rules as Plan.
    static func block(_ block: ContextPack.Block) -> TrainingBlock? {
        guard let start = PlanImporter.day(block.start), let focus = TrainingFocus(rawValue: block.focus) else {
            return nil
        }
        return TrainingBlock(
            focus: focus, start: start, plannedWeeks: block.plannedWeeks, isDeclared: true, name: block.name,
            routineIDs: (block.routines ?? []).map { UUID.stable("overreach.analysis.routine:\($0)") },
            sessionsPerWeek: block.sessionsPerWeek, minSessionsPerWeek: block.minSessionsPerWeek,
            maxSessionsPerWeek: block.maxSessionsPerWeek
        )
    }
}
