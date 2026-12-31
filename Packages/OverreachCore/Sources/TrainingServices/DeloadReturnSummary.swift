import Analytics
import Domain
import Foundation

/// Local context for the optional follow-up detail. Counts remain in strength sets.
public struct DeloadReturnSummary: Hashable, Sendable {
    public struct Lift: Hashable, Sendable {
        public let name: String
        public let result: DeloadReturnComparison.Result
    }

    public struct Week: Hashable, Sendable {
        public let record: DeloadRecord
        public let logged: DeloadFollowThrough.Dose
        public let reference: DeloadFollowThrough.Dose?

        /// Negative values indicate more logged sets than the comparable preceding period.
        public var loggedReduction: Double? {
            guard let reference, reference.workingSets > 0 else { return nil }
            return 100 * (1 - Double(logged.workingSets) / Double(reference.workingSets))
        }
    }

    public let lifts: [Lift]
    public let weeks: [Week]

    public static func assess(
        records: [DeloadRecord], training: TrainingRecord, now: Date, calendar: Calendar
    ) -> Self {
        var seen = Set<UUID>()
        let sessions = training.sessions.filter {
            $0.isCompleted(through: now) && seen.insert($0.id).inserted
        }
        let known = Set(training.exercises.map(\.id))
        let unmatched = StrengthActivityMatching.match(
            sessions: sessions, activities: StrengthActivityMatching.removingDuplicates(training.recordings)
        ).unmatched
        let results = DeloadReturnComparison.compare(
            records: records, sessions: training.sessions, checkIns: training.checkIns,
            unmatchedActivities: unmatched.map(\.startedAt),
            assistedExerciseIDs: Set(training.exercises.filter {
                $0.effectiveProgressionProfile == .assistedBodyweight
                    || training.settings[$0.id]?.assistanceStepKg != nil
            }.map(\.id)), through: now, calendar: calendar
        ).filter(\.eligible)
        let lifts = results.compactMap { result -> Lift? in
            guard let exercise = training.exercises.first(where: { $0.id == result.exerciseID }) else { return nil }
            return Lift(name: exercise.name, result: result)
        }
        let starts = Set(lifts.flatMap { $0.result.qualifyingStarts })
        func signature(_ sessions: [StrengthSession]) -> [String]? {
            guard !sessions.isEmpty else { return nil }
            var result: [String] = []
            for session in sessions {
                let entries = session.entries.filter { $0.sets.contains(where: \.isWorking) }
                guard !entries.isEmpty, entries.allSatisfy({ known.contains($0.exerciseID) }) else { return nil }
                let ids = entries.map { $0.exerciseID.uuidString }.sorted().joined(separator: ",")
                result.append("\(session.source.rawValue):\(ids)")
            }
            return result.sorted()
        }
        let weeks = records.filter { starts.contains($0.start) }.sorted { $0.start < $1.start }.map { record in
            let end = record.start.adding(days: record.days, calendar: calendar)
            let previous = record.start.adding(days: -record.days, calendar: calendar)..<record.start
            let range = record.start..<end
            func within(_ date: Date, _ range: Range<CalendarDay>) -> Bool {
                range.contains(CalendarDay(date, calendar: calendar))
            }
            let logged = sessions.filter { within($0.startedAt, range) }
            let baseline = sessions.filter { within($0.startedAt, previous) }
            let comparable = !unmatched.contains { within($0.startedAt, range) || within($0.startedAt, previous) }
                && signature(logged) != nil && signature(logged) == signature(baseline)
            return Week(record: record,
                        logged: DeloadFollowThrough.dose(sessions: sessions, range: range, calendar: calendar),
                        reference: comparable
                            ? DeloadFollowThrough.dose(sessions: sessions, range: previous, calendar: calendar) : nil)
        }
        return Self(lifts: lifts, weeks: weeks)
    }
}
