import Analytics
import Domain
import Foundation

/// A shared answer for the optional check-in after a newly accepted deload (ADR-0066).
public struct DeloadFollowThroughAssessment: Hashable, Sendable {
    public let record: DeloadRecord
    public let logged: DeloadFollowThrough.Dose
    /// Equal-length preceding window, only with the same exercises, source and session distribution.
    public let reference: DeloadFollowThrough.Dose?
    public let unloggedStrengthSessions: Int
    public let runs: Int?
    public let evidence: EvidenceReference
    public let returns: DeloadReturnSummary

    public static func assess(
        profile: AthleteProfile, training: TrainingRecord, familiarStrengthDue: Bool, now: Date,
        settings: DeloadFollowThrough.Settings = .init(), calendar: Calendar = .current
    ) -> Self? {
        let today = CalendarDay(now, calendar: calendar)
        guard familiarStrengthDue,
              !profile.deloads.contains(where: { $0.contains(today, calendar: calendar) }),
              let record = profile.deloads.max(by: { $0.start < $1.start }),
              DeloadFollowThrough.eligible(record, today: today, settings: settings, calendar: calendar)
        else { return nil }
        let end = record.start.adding(days: record.days, calendar: calendar)
        let range = record.start..<end
        let previous = record.start.adding(days: -record.days, calendar: calendar)..<record.start
        var seen = Set<UUID>()
        let completed = training.sessions.filter { $0.isCompleted(through: now) && seen.insert($0.id).inserted }
        let logged = completed.filter { range.contains(CalendarDay($0.startedAt, calendar: calendar)) }
        let baseline = completed.filter { previous.contains(CalendarDay($0.startedAt, calendar: calendar)) }
        let recordings = StrengthActivityMatching.removingDuplicates(training.recordings)
        let unmatched = StrengthActivityMatching.match(sessions: completed, activities: recordings).unmatched
        let missing = unmatched.filter { range.contains(CalendarDay($0.startedAt, calendar: calendar)) }.count
        let known = Set(training.exercises.map(\.id))
        func signature(_ sessions: [StrengthSession]) -> [String]? {
            guard !sessions.isEmpty, sessions.allSatisfy({ !$0.entries.isEmpty }) else { return nil }
            var result: [String] = []
            for session in sessions {
                var ids: [String] = []
                for entry in session.entries where entry.sets.contains(where: \.isWorking) {
                    guard known.contains(entry.exerciseID) else { return nil }
                    ids.append(entry.exerciseID.uuidString)
                }
                guard !ids.isEmpty else { return nil }
                result.append("\(session.source.rawValue):\(ids.sorted().joined(separator: ","))")
            }
            return result.isEmpty ? nil : result.sorted()
        }
        let baselineMissing = unmatched.contains { previous.contains(CalendarDay($0.startedAt, calendar: calendar)) }
        let comparable = missing == 0 && !baselineMissing && logged.count == baseline.count
            && signature(logged) != nil && signature(logged) == signature(baseline)
        let runs = training.runReadFailed ? nil : RunDeduplication.removingDuplicates(training.runs).filter {
            range.contains(CalendarDay($0.startedAt, calendar: calendar))
                && $0.durationSeconds.isFinite && $0.durationSeconds > 0
                && $0.startedAt.addingTimeInterval($0.durationSeconds) <= now
        }.count
        return Self(
            record: record, logged: DeloadFollowThrough.dose(sessions: completed, range: range, calendar: calendar),
            reference: comparable
                ? DeloadFollowThrough.dose(sessions: completed, range: previous, calendar: calendar) : nil,
            unloggedStrengthSessions: missing, runs: runs, evidence: DeloadFollowThrough.evidence,
            returns: .assess(records: profile.deloads, training: training, now: now, calendar: calendar)
        )
    }
}
