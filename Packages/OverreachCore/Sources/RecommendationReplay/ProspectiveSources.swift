import Domain
import Foundation

extension ProspectiveCounts {
    struct Sources {
        var records: [UUID: [RecommendationRecord]]
        var sessions: [String: [StrengthSession]]
        var runs: [String: [RunActivity]]
        var metrics: [String: [DailyMetrics]]

        init(_ backup: BackupDocument) {
            let logs = backup.sessions.compactMap(\.recommendationLog)
                .filter { $0.version <= RecommendationLog.currentVersion }
            records = Dictionary(grouping: logs.flatMap(\.records), by: \.id)
            sessions = Dictionary(grouping: backup.sessions, by: { $0.id.uuidString.lowercased() })
            runs = Dictionary(grouping: backup.garmin?.runs ?? [], by: \.id)
            metrics = Dictionary(grouping: backup.garmin?.metrics ?? [], by: { $0.day.description })
        }

        func sessionDay(_ id: String, sport: TrainingDiscipline) -> Int? {
            let follow = ProspectiveInput.FollowUp(
                decisionID: UUID(), policy: .init(family: "", revision: 0),
                measure: sport == .strength ? .strength : .running,
                day: "", sessionID: id, comparable: true
            )
            return sourceDay(follow, sport: sport)
        }

        func sessionTime(_ id: String, sport: TrainingDiscipline) -> Date? {
            if sport == .strength {
                let matches = sessions[id.lowercased()] ?? []
                guard matches.count == 1, let session = matches.first, session.endedAt != nil else { return nil }
                return session.startedAt
            }
            let matches = runs[id] ?? []
            guard matches.count == 1, let run = matches.first, run.durationSeconds > 0 else { return nil }
            return run.startedAt
        }

        func owningSets(_ record: RecommendationRecord) -> [UUID: [WorkoutSet]] {
            let owners = sessions.values.flatMap { $0 }.filter {
                $0.recommendationLog?.records.contains(where: { $0.id == record.id }) == true
            }
            guard owners.count == 1, let owner = owners.first else { return [:] }
            let entries = owner.entries.filter { $0.id == record.entryID }
            guard entries.count == 1, let entry = entries.first,
                entry.sets.filter({ $0.id == record.sourceSetID }).count == 1
            else { return [:] }
            return Dictionary(grouping: entry.sets, by: \.id)
        }

        func ownedExercise(_ recordID: UUID, sessionID: String) -> UUID? {
            guard let matches = records[recordID], matches.count == 1, let record = matches.first,
                let owners = sessions[sessionID.lowercased()], owners.count == 1, let owner = owners.first,
                owner.recommendationLog?.records.contains(where: { $0.id == recordID }) == true
            else { return nil }
            let entries = owner.entries.filter { $0.id == record.entryID }
            guard entries.count == 1, let entry = entries.first,
                entry.sets.filter({ $0.id == record.sourceSetID }).count == 1 else { return nil }
            return entry.exerciseID
        }

        func sessionEnd(_ id: String, sport: TrainingDiscipline) -> Date? {
            if sport == .strength {
                let matches = sessions[id.lowercased()] ?? []
                guard matches.count == 1 else { return nil }
                return matches.first?.endedAt
            }
            let matches = runs[id] ?? []
            guard matches.count == 1, let run = matches.first else { return nil }
            guard let duration = run.elapsedSeconds, duration.isFinite, duration > 0 else { return nil }
            return run.startedAt.addingTimeInterval(duration)
        }

        func recoveryValid(_ context: ProspectiveInput.Context, sport: TrainingDiscipline) -> Bool {
            guard let first = context.firstNightID, let second = context.secondNightID, first != second,
                let device = context.firstDeviceID, !device.isEmpty, device == context.secondDeviceID,
                let before = metrics[first], before.count == 1, let after = metrics[second], after.count == 1,
                let beforeNight = before.first, let afterNight = after.first,
                let baseline = beforeNight.hrvRMSSDMs, baseline.isFinite, baseline > 0,
                let result = afterNight.hrvRMSSDMs, result.isFinite, result > 0,
                let firstNight = beforeNight.hrvReadingInterval(.rmssd),
                let secondNight = afterNight.hrvReadingInterval(.rmssd),
                let start = sessionTime(context.nextSessionID, sport: sport),
                let end = sessionEnd(context.nextSessionID, sport: sport)
            else { return false }
            let day: TimeInterval = 86_400
            guard firstNight.upperBound < start, start.timeIntervalSince(firstNight.upperBound) <= day,
                secondNight.lowerBound > end, secondNight.lowerBound.timeIntervalSince(end) <= day
            else { return false }
            let nights = metrics.values.flatMap { $0 }.compactMap { $0.hrvReadingInterval(.rmssd) }
            return !nights.contains { $0.upperBound > firstNight.upperBound && $0.upperBound < start }
                && !nights.contains { $0.lowerBound > end && $0.lowerBound < secondNight.lowerBound }
        }

        /// Call after validating the paired nights and device provenance.
        func recoveryChange(_ context: ProspectiveInput.Context) -> ProspectiveInput.Change? {
            guard let first = context.firstNightID, let second = context.secondNightID,
                let before = metrics[first]?.first?.hrvRMSSDMs,
                let after = metrics[second]?.first?.hrvRMSSDMs,
                before.isFinite, after.isFinite, before > 0, after > 0
            else { return nil }
            return after > before ? .higher : after < before ? .lower : .same
        }

        func recoveryObserved(_ context: ProspectiveInput.Context, by day: Int) -> Bool {
            guard let second = context.secondNightID,
                let interval = metrics[second]?.first?.hrvReadingInterval(.rmssd)
            else { return false }
            return ProspectiveCounts.utcDay(interval.upperBound) <= day
        }

        func performanceChange(_ context: ProspectiveInput.Context, measure: ProspectiveInput.Measure, recordID: UUID?)
            -> ProspectiveInput.Change? {
            if measure == .running {
                guard let before = runs[context.baselineSessionID], before.count == 1, let first = before.first,
                    let after = runs[context.nextSessionID], after.count == 1, let second = after.first,
                    let hr = first.averageHeartRate, hr > 0, hr == second.averageHeartRate,
                    first.durationSeconds > 0, second.durationSeconds > 0,
                    first.distanceMeters > 0, second.distanceMeters > 0
                else { return nil }
                return Self.direction(first.distanceMeters / first.durationSeconds,
                                      second.distanceMeters / second.durationSeconds)
            }
            guard measure == .strength || measure == .strengthRPE,
                let before = sessions[context.baselineSessionID.lowercased()], before.count == 1,
                let after = sessions[context.nextSessionID.lowercased()], after.count == 1,
                let first = before.first, let second = after.first
            else { return nil }
            let exercise = recordID.flatMap { ownedExercise($0, sessionID: context.baselineSessionID) }
            if recordID != nil && exercise == nil { return nil }
            let candidates = first.entries.filter { exercise == nil || $0.exerciseID == exercise }
            let pairs = candidates.compactMap { entry -> (WorkoutSet, WorkoutSet)? in
                let matches = second.entries.filter { $0.exerciseID == entry.exerciseID }
                guard matches.count == 1, let other = matches.first,
                    first.entries.filter({ $0.exerciseID == entry.exerciseID }).count == 1,
                    let left = Self.firstWorking(entry), let right = Self.firstWorking(other),
                    left.target == right.target, left.set.weightKg == right.set.weightKg,
                    left.set.weightKg == left.target.weightKg
                else { return nil }
                return (left.set, right.set)
            }
            guard pairs.count == 1, let pair = pairs.first else { return nil }
            if measure == .strength {
                guard let oldReps = pair.0.reps, let newReps = pair.1.reps,
                    oldReps > 0, newReps > 0 else { return nil }
                return Self.direction(Double(oldReps), Double(newReps))
            }
            guard let oldRPE = pair.0.rpe, let newRPE = pair.1.rpe,
                (1...10).contains(oldRPE), (1...10).contains(newRPE) else { return nil }
            return Self.direction(oldRPE, newRPE)
        }

        func uniquePartner(_ id: String, sport: TrainingDiscipline, before start: Date) -> Date? {
            if sport == .running {
                let uncertain = runs.values.flatMap { $0 }.contains { run in
                    guard run.startedAt < start else { return false }
                    guard let elapsed = run.elapsedSeconds, elapsed.isFinite, elapsed > 0 else {
                        let fallback = max(0, run.durationSeconds)
                        return run.startedAt.addingTimeInterval(fallback) >= start.addingTimeInterval(-48 * 3600)
                    }
                    return run.startedAt.addingTimeInterval(elapsed) >= start
                }
                if uncertain { return nil }
            }
            let ids = sport == .strength ? Array(sessions.keys) : Array(runs.keys)
            let candidates = ids.compactMap { candidate -> (String, Date)? in
                guard let end = sessionEnd(candidate, sport: sport), end < start,
                    start.timeIntervalSince(end) <= 48 * 3600 else { return nil }
                return (candidate, end)
            }
            guard candidates.count == 1, let partner = candidates.first,
                partner.0.lowercased() == id.lowercased() else { return nil }
            return partner.1
        }

        func observedChange(_ context: ProspectiveInput.Context, measure: ProspectiveInput.Measure, recordID: UUID?)
            -> ProspectiveInput.Change? {
            measure == .recovery
                ? recoveryChange(context) : performanceChange(context, measure: measure, recordID: recordID)
        }

        private static func firstWorking(_ entry: ExerciseEntry)
            -> (set: WorkoutSet, target: RecordedExerciseTarget.Set)? {
            guard let target = entry.recordedStrengthTarget, !target.differentEquipment,
                let first = target.sets.first, !target.unavailableSetIndices.contains(0),
                let id = target.performedSetIDs?[0],
                entry.sets.filter({ $0.id == id }).count == 1,
                let set = entry.sets.first(where: { $0.kind == .working || $0.kind == .failure }),
                set.id == id, set.kind == .working,
                set.differentExecutionStandard != true, set.completedAt != nil
            else { return nil }
            return (set, first)
        }

        private static func direction(_ before: Double, _ after: Double) -> ProspectiveInput.Change? {
            guard before.isFinite, after.isFinite else { return nil }
            return after > before ? .higher : after < before ? .lower : .same
        }

        func hasActivity(_ sport: TrainingDiscipline, from start: Date, through end: Date) -> Bool {
            if sport == .strength {
                return sessions.values.flatMap { $0 }.contains {
                    $0.startedAt <= end && ($0.endedAt ?? .distantFuture) >= start
                }
            }
            return runs.values.flatMap { $0 }.contains { run in
                let duration = run.elapsedSeconds ?? run.durationSeconds
                let finish = duration > 0 ? run.startedAt.addingTimeInterval(duration) : .distantFuture
                return run.startedAt <= end && finish >= start
            }
        }

        func hasTime(_ time: Date, sport: TrainingDiscipline) -> Bool {
            if sport == .strength {
                let allSessions: [StrengthSession] = sessions.values.flatMap { $0 }
                let matches = allSessions.filter { $0.startedAt == time && $0.endedAt != nil }
                return matches.count == 1
            }
            let allRuns: [RunActivity] = runs.values.flatMap { $0 }
            let matches = allRuns.filter { $0.startedAt == time && $0.durationSeconds > 0 }
            return matches.count == 1
        }

        func isNext(_ context: ProspectiveInput.Context, sport: TrainingDiscipline) -> Bool {
            guard let baseline = sessionTime(context.baselineSessionID, sport: sport),
                let next = sessionTime(context.nextSessionID, sport: sport), next > baseline
            else { return false }
            let times: [Date]
            if sport == .strength {
                times = sessions.values.flatMap { $0 }.map(\.startedAt)
            } else {
                times = runs.values.flatMap { $0 }.map(\.startedAt)
            }
            return !times.contains { $0 > baseline && $0 < next }
                && times.filter { $0 == baseline }.count == 1
                && times.filter { $0 == next }.count == 1
        }

        func sourceDay(_ follow: ProspectiveInput.FollowUp, sport: TrainingDiscipline) -> Int? {
            if (follow.measure == .strength || follow.measure == .strengthRPE) && sport != .strength { return nil }
            if follow.measure == .running && sport != .running { return nil }
            if sport == .strength {
                let matches = sessions[follow.sessionID.lowercased()] ?? []
                guard matches.count == 1, let session = matches.first, session.endedAt != nil else { return nil }
                return ProspectiveCounts.utcDay(session.startedAt)
            }
            let matches = runs[follow.sessionID] ?? []
            guard matches.count == 1, let run = matches.first, run.durationSeconds > 0 else { return nil }
            return ProspectiveCounts.utcDay(run.startedAt)
        }
    }
}
