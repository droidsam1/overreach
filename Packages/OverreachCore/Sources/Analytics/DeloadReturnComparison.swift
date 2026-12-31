import Domain
import Foundation

/// Descriptive returns after explicitly accepted weeks. No response changes a recommendation.
public enum DeloadReturnComparison {
    public struct Result: Hashable, Sendable {
        public let exerciseID: UUID
        public let matched: Int
        public let improved: Int
        public let unchanged: Int
        public let worse: Int
        public let missing: Int
        public let qualifyingStarts: [CalendarDay]

        /// One return cannot describe a typical response.
        public var eligible: Bool { matched >= 2 }
    }

    private struct Counts {
        var better = 0
        var same = 0
        var worse = 0
        var missing = 0
        var used: Set<UUID> = []
        var starts: [CalendarDay] = []
    }

    private struct Context {
        let records: [DeloadRecord]
        let accepted: [DeloadRecord]
        let sessions: [StrengthSession]
        let checkIns: [CheckIn]
        let unmatchedActivities: [Date]
        let today: CalendarDay
        let calendar: Calendar
    }

    private struct Exposure {
        let session: StrengthSession
        let target: RecordedExerciseTarget.Set
        let reps: Int
    }

    /// The 14-day search window and two-return floor are descriptive product heuristics.
    public static func compare(
        records: [DeloadRecord], sessions: [StrengthSession], checkIns: [CheckIn] = [],
        unmatchedActivities: [Date] = [],
        assistedExerciseIDs: Set<UUID>,
        through now: Date, calendar: Calendar
    ) -> [Result] {
        let today = CalendarDay(now, calendar: calendar)
        let cutoff = today.adding(days: -90, calendar: calendar)
        let accepted = records.filter {
            $0.start >= cutoff && $0.days > 0 && $0.followUp?.acceptedOn == $0.start
                && $0.start.adding(days: $0.days, calendar: calendar) <= today
        }.sorted { $0.start < $1.start }
        var seen = Set<UUID>()
        let completed = sessions.filter {
            $0.isCompleted(through: now) && seen.insert($0.id).inserted
        }.sorted { $0.startedAt < $1.startedAt }
        let context = Context(records: records, accepted: accepted, sessions: completed, checkIns: checkIns,
                              unmatchedActivities: unmatchedActivities, today: today, calendar: calendar)
        var counts: [UUID: Counts] = [:]
        for index in accepted.indices {
            accumulate(index, context: context, counts: &counts)
        }
        return counts.filter { !assistedExerciseIDs.contains($0.key) }.map { id, count in
            Result(exerciseID: id, matched: count.better + count.same + count.worse,
                   improved: count.better, unchanged: count.same, worse: count.worse, missing: count.missing,
                   qualifyingStarts: count.starts)
        }.sorted { $0.exerciseID.uuidString < $1.exerciseID.uuidString }
    }

    private static func accumulate(_ index: Int, context: Context, counts: inout [UUID: Counts]) {
        let record = context.accepted[index]
        let calendar = context.calendar
        let end = record.start.adding(days: record.days, calendar: calendar)
        let lower = record.start.adding(days: -14, calendar: calendar)
        let tomorrow = context.today.adding(days: 1, calendar: calendar)
        let nextStart = context.accepted.dropFirst(index + 1).first?.start ?? tomorrow
        let upper = min(nextStart, min(tomorrow,
                                       end.adding(days: 14, calendar: calendar)))
        guard !overlaps(index, context: context), !hasUnmatched(in: lower..<end, context: context),
              !hasSymptoms(in: lower..<upper, context: context) else { return }
        func day(_ session: StrengthSession) -> CalendarDay { CalendarDay(session.startedAt, calendar: calendar) }
        let outside = context.sessions.filter { session in
            !context.records.contains { $0.contains(day(session), calendar: calendar) }
        }
        let before = outside.filter { day($0) >= lower && day($0) < record.start }
        let after = outside.filter { day($0) >= end && day($0) < upper }
        let reduced = context.sessions.filter { day($0) >= record.start && day($0) < end }
        for id in Set(before.flatMap(\.entries).map(\.exerciseID)) {
            guard let prior = before.reversed().first(where: { fullCandidate(id, in: $0) }),
                  let baseline = exposure(id, in: prior),
                  !crossesRecord(from: day(prior), to: record.start, context: context) else { continue }
            let candidate = after.first { fullCandidate(id, in: $0) }
            let crosses = candidate.map {
                crossesRecord(from: end, to: day($0).adding(days: 1, calendar: calendar), context: context)
            } ?? false
            let next = crosses || hasUnknownReturn(candidate, end: end, upper: upper, context: context)
                ? nil : candidate.flatMap { exposure(id, in: $0) }
            guard reduced.contains(where: { session in
                guard session.source == baseline.session.source, session.rotationCap == nil else { return false }
                return session.entries.contains { $0.exerciseID == id && loggedReducedExposure($0, baseline: baseline) }
            }) else { continue }
            var count = counts[id, default: Counts()]
            count.starts.append(record.start)
            if let next, baseline.session.source == next.session.source,
               baseline.target == next.target, !count.used.contains(baseline.session.id),
               !count.used.contains(next.session.id) {
                count.used.insert(baseline.session.id)
                count.used.insert(next.session.id)
                if next.reps > baseline.reps {
                    count.better += 1
                } else if next.reps == baseline.reps {
                    count.same += 1
                } else {
                    count.worse += 1
                }
            } else {
                count.missing += 1
            }
            counts[id] = count
        }
    }

    private static func crossesRecord(from lower: CalendarDay, to upper: CalendarDay, context: Context) -> Bool {
        context.records.contains {
            $0.start < upper && $0.start.adding(days: $0.days, calendar: context.calendar) > lower
        }
    }

    private static func hasUnknownReturn(
        _ candidate: StrengthSession?, end: CalendarDay, upper: CalendarDay, context: Context
    ) -> Bool {
        context.unmatchedActivities.contains {
            let day = CalendarDay($0, calendar: context.calendar)
            let candidateDay = candidate.map { CalendarDay($0.startedAt, calendar: context.calendar) }
            return day >= end && day < upper && (candidateDay.map { day <= $0 } ?? true)
        }
    }

    private static func hasUnmatched(in range: Range<CalendarDay>, context: Context) -> Bool {
        context.unmatchedActivities.contains { range.contains(CalendarDay($0, calendar: context.calendar)) }
    }

    private static func hasSymptoms(in range: Range<CalendarDay>, context: Context) -> Bool {
        context.checkIns.contains { checkIn in
            range.contains(checkIn.day) && (checkIn.isSick || checkIn.exerciseWarningSigns == true
                || checkIn.localizedPain != nil || checkIn.reportsLifeStress == true
                || checkIn.deviationCause?.isExplanation == true)
        }
    }

    private static func loggedReducedExposure(_ entry: ExerciseEntry, baseline: Exposure) -> Bool {
        guard let target = entry.targetForReview, target.isReducedDay == true,
              !target.differentEquipment else { return false }
        guard let prior = baseline.session.entries.first(where: { $0.exerciseID == entry.exerciseID }),
              let priorVolume = loggedVolume(prior), let volume = loggedVolume(entry), volume < priorVolume
        else { return false }
        let working = entry.sets.filter(\.isWorking)
        return target.sets.indices.contains { index in
            guard !target.unavailableSetIndices.contains(index) else { return false }
            let set: WorkoutSet?
            if let links = target.performedSetIDs {
                set = working.first { $0.id == links[index] }
            } else {
                set = working.indices.contains(index) ? working[index] : nil
            }
            guard let set, let reps = set.reps, reps > 0 else { return false }
            guard let weight = set.weightKg, let priorWeight = baseline.target.weightKg,
                  weight.isFinite, weight >= 0, weight <= priorWeight, reps <= baseline.reps else { return false }
            let priorCount = baseline.session.entries.filter { $0.exerciseID == entry.exerciseID }
                .flatMap(\.sets).filter(\.isWorking).count
            return weight < priorWeight || reps < baseline.reps || working.count < priorCount
        }
    }
    private static func loggedVolume(_ entry: ExerciseEntry) -> Double? {
        let working = entry.sets.filter(\.isWorking)
        guard !working.isEmpty else { return nil }
        var volume = 0.0
        for set in working {
            guard let weight = set.weightKg, weight.isFinite, weight > 0,
                  let reps = set.reps, reps > 0 else { return nil }
            volume += weight * Double(reps)
        }
        return volume.isFinite ? volume : nil
    }
    private static func overlaps(_ index: Int, context: Context) -> Bool {
        let record = context.accepted[index]
        let end = record.start.adding(days: record.days, calendar: context.calendar)
        return context.accepted.enumerated().contains { otherIndex, other in
            otherIndex != index && other.start < end
                && other.start.adding(days: other.days, calendar: context.calendar) > record.start
        }
    }

    private static func fullCandidate(_ id: UUID, in session: StrengthSession) -> Bool {
        session.entries.contains { $0.exerciseID == id && $0.targetForReview?.isReducedDay != true }
    }

    private static func exposure(_ id: UUID, in session: StrengthSession) -> Exposure? {
        let entries = session.entries.filter { $0.exerciseID == id }
        guard entries.count == 1, let entry = entries.first, entry.countsForProgression,
              let target = entry.targetForReview, target.isReducedDay == false,
              !target.differentEquipment, target.unavailableSetIndices.isEmpty, session.rotationCap == nil,
              let planned = target.sets.first, target.startingSets.map({ $0.first == planned }) ?? true,
              let load = planned.weightKg, load.isFinite, load > 0, planned.reps > 0,
              (1...10).contains(planned.targetRPE),
              let set = entry.sets.first(where: \.isWorking), set.kind == .working,
              target.performedSetIDs.map({ $0[0] == set.id }) ?? true,
              let actual = set.weightKg, StrengthPerformance.sameLoad(actual, load),
              let reps = set.reps, reps > 0 else { return nil }
        return Exposure(session: session, target: planned, reps: reps)
    }
}
