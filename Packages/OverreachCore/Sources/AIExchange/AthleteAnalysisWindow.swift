import Analytics
import Domain
import Foundation

// MARK: - Windows

extension AthleteAnalysisBuilder.Context {
    typealias Builder = AthleteAnalysisBuilder

    func window(_ weeks: [(AthleteAnalysisBuilder.CalendarWeek, AthleteAnalysis.Week)]) -> AthleteAnalysis.Window {
        let days = weeks.flatMap(\.0.days)
        let coveredDays = Set(days.filter(covered))
        let complete = weeks.filter { $0.1.coveredDays == 7 }.map(\.1)
        let completeDays = Set(weeks.filter { $0.1.coveredDays == 7 }.flatMap(\.0.days))
        let sessions = sessions(in: coveredDays)
        let runs = runs(in: coveredDays)
        let sets = sessions.flatMap { $0.value.entries.flatMap(\.sets) }
        let working = sets.filter(\.isWorking)
        let load = sessionLoad(sessions)
        let halves = complete.count / 2
        let loadRate = { (rows: ArraySlice<AthleteAnalysis.Week>) -> Double? in
            guard !rows.isEmpty else { return nil }
            let total = rows.reduce(0) { $0 + ($1.sessionLoad ?? 0) }
            return Builder.rounded(total / Double(rows.count), places: 0)
        }
        var window = AthleteAnalysis.Window(
            weeks: weeks.count, from: weeks.first?.0.start.description ?? asOf.description, to: asOf.description,
            coverage: .init(
                completeWeeks: complete.count,
                partialWeeks: weeks.filter { (1..<7).contains($0.1.coveredDays) }.count,
                uncoveredWeeks: weeks.filter { $0.1.coveredDays == 0 }.count,
                coveredDays: coveredDays.count
            ),
            strength: .init(
                sessions: sessions.count,
                sessionsPerWeek: rate(complete.map { Double($0.strengthSessions ?? 0) }),
                trainingDays: Set(sessions.map(\.day) + runs.map(\.day)).count,
                activities: sessions.count + runs.count,
                workingSets: working.count,
                warmupSets: sets.count - working.count,
                workingSetsWithRPE: working.filter { $0.rpe != nil }.count,
                watchMatchedSessions: sessions.filter(\.watchMatched).count,
                watchUnmatchedRecordings: records.unmatchedRecordings.filter { coveredDays.contains($0.day) }.count,
                sessionLoad: load.sessions > 0 ? Builder.rounded(load.total, places: 0) : nil,
                sessionLoadSessions: load.sessions,
                sessionLoadEarlierPerWeek: halves > 0 ? loadRate(complete.prefix(halves)) : nil,
                sessionLoadLaterPerWeek: halves > 0 ? loadRate(complete.suffix(halves)) : nil,
                sources: Array(Set(sessions.map(\.source))).sorted()
            ),
            muscles: muscles(sessions, perWeek: self.sessions(in: completeDays), completeWeeks: complete.count),
            exercises: exercises(sessions),
            running: running(runs, complete: complete, days: coveredDays),
            recovery: recovery(days.filter(covered)),
            pain: pain(runs, days: coveredDays),
            missing: []
        )
        window.missing = missing(window)
        return window
    }

    private func rate(_ values: [Double]) -> AthleteAnalysis.Rate {
        let total = values.reduce(0, +)
        return .init(
            total: total, weeks: values.count,
            perWeek: values.isEmpty ? nil : Builder.rounded(total / Double(values.count), places: 2),
            minimum: values.min(), maximum: values.max(), zeroWeeks: values.filter { $0 == 0 }.count
        )
    }

    // MARK: Strength

    /// Effective sets by muscle with the app's rule; `direct` is the same rule without secondary muscles.
    func muscleVolume(_ sessions: [AthleteAnalysisRecords.Session]) -> [MuscleGroup: (direct: Double, total: Double)] {
        let primaryOnly = records.exercises.mapValues { exercise in
            var copy = exercise
            copy.secondaryMuscles = []
            return copy
        }
        var result: [MuscleGroup: (direct: Double, total: Double)] = [:]
        for session in sessions {
            for (muscle, sets) in StrengthMetrics.effectiveSets(in: session.value, exercises: records.exercises) {
                result[muscle, default: (0, 0)].total += sets
            }
            for (muscle, sets) in StrengthMetrics.effectiveSets(in: session.value, exercises: primaryOnly) {
                result[muscle, default: (0, 0)].direct += sets
            }
        }
        return result
    }

    private func muscles(
        _ sessions: [AthleteAnalysisRecords.Session], perWeek: [AthleteAnalysisRecords.Session], completeWeeks: Int
    ) -> [AthleteAnalysis.MuscleVolume] {
        // The weekly rate uses complete weeks only, so a partial week neither inflates nor dilutes it.
        let weekly = muscleVolume(perWeek)
        return muscleVolume(sessions).map { muscle, volume in
            AthleteAnalysis.MuscleVolume(
                muscle: muscle.rawValue, directSets: Builder.rounded(volume.direct),
                fractionalSets: Builder.rounded(volume.total - volume.direct),
                effectiveSets: Builder.rounded(volume.total),
                effectiveSetsPerWeek: completeWeeks > 0
                    ? Builder.rounded((weekly[muscle]?.total ?? 0) / Double(completeWeeks)) : nil,
                evidenceKey: ProgressionEvidence.effectiveSetThreshold.key
            )
        }
        .sorted { $0.muscle < $1.muscle }
    }

    private func exercises(_ sessions: [AthleteAnalysisRecords.Session]) -> [AthleteAnalysis.ExerciseSummary] {
        let values = sessions.map(\.value)
        let status = Dictionary(
            pack.exerciseTrends.map { ($0.exercise, $0.status) }, uniquingKeysWith: { lhs, _ in lhs }
        )
        let ids = Set(values.flatMap { $0.entries.map(\.exerciseID) })
        return ids.compactMap { id -> AthleteAnalysis.ExerciseSummary? in
            guard let name = records.exerciseNames[id] else { return nil }
            let sets = values.flatMap { $0.entries.filter { $0.exerciseID == id }.flatMap(\.sets) }
            let working = sets.filter(\.isWorking)
            let points = ExerciseExposure.history(of: id, in: values).compactMap { exposure in
                exposure.bestEstimatedOneRepMax.map {
                    AthleteAnalysis.Point(
                        date: CalendarDay(exposure.date, calendar: calendar).description, kg: Builder.rounded($0)
                    )
                }
            }
            let excluded = ExerciseExposure.excludedSessions(of: id, in: values)
            let exclusions = ExposureExclusion.allCases.compactMap { reason in
                excluded[reason].map { AthleteAnalysis.ExcludedSessions(reason: reason.rawValue, sessions: $0) }
            }
            return .init(
                exercise: name,
                exposures: ExerciseExposure.history(of: id, in: values).count,
                excludedSessions: exclusions.isEmpty ? nil : exclusions,
                workingSets: working.count, warmupSets: sets.count - working.count,
                workingSetsWithRPE: working.filter { $0.rpe != nil }.count,
                unmapped: records.exercises[id] == nil ? true : nil,
                firstEstimatedOneRepMax: points.first, lastEstimatedOneRepMax: points.last,
                bestEstimatedOneRepMax: points.max { $0.kg < $1.kg },
                status: status[name],
                evidenceKey: ProgressionEvidence.estimatedOneRepMax.key
            )
        }
        .sorted { $0.exercise < $1.exercise }
    }

    // MARK: Running

    private func running(
        _ runs: [AthleteAnalysisRecords.Run], complete: [AthleteAnalysis.Week], days: Set<CalendarDay>
    ) -> AthleteAnalysis.Running {
        let split = runs.filter { $0.value.runWalk != nil }
        let longest = split.max { lhs, rhs in
            (lhs.value.longestContinuousRunMeters, rhs.day) < (rhs.value.longestContinuousRunMeters, lhs.day)
        }
        let sum = { (values: [Double]) in values.isEmpty ? nil : Builder.rounded(values.reduce(0, +), places: 0) }
        return .init(
            runs: runs.count,
            runsPerWeek: rate(complete.map { Double($0.runs ?? 0) }),
            duplicatesRemoved: records.duplicateRuns.filter(days.contains).count,
            distanceMeters: Builder.rounded(runs.reduce(0) { $0 + $1.value.distanceMeters }, places: 0),
            durationSeconds: Builder.rounded(runs.reduce(0) { $0 + $1.value.durationSeconds }, places: 0),
            longestRunMeters: runs.map(\.value.distanceMeters).max().map { Builder.rounded($0, places: 0) },
            runsWithRunWalk: split.count,
            runningDistanceMeters: sum(split.compactMap { $0.value.runWalk?.running?.distanceMeters ?? 0 }),
            walkingDistanceMeters: sum(split.compactMap { $0.value.runWalk?.walking?.distanceMeters ?? 0 }),
            longestContinuousRunMeters: longest.map { Builder.rounded($0.value.longestContinuousRunMeters, places: 0) },
            longestContinuousRunDate: longest?.day.description,
            runsWithoutContinuityData: runs.count - split.count,
            sources: Array(Set(runs.map(\.value.source.rawValue))).sorted(),
            evidenceKey: RunWalkProgression.evidence.key
        )
    }
}
