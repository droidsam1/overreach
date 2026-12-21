import Domain
import Foundation

/// A stable reference to one recorded training activity. Source records that have already been matched are
/// supplied once by the caller; this projection does not perform matching.
public enum RecordedSessionReference: Hashable, Sendable {
    case strengthSession(UUID)
    case strengthRecording(source: DataSourceKind, id: String)
    case run(source: DataSourceKind, id: String)
    case cardio(source: DataSourceKind, id: String, sport: RecordedSport)
}

/// Recorded training facts for one local calendar day (ADR-0072).
public struct RecordedDay: Hashable, Sendable {
    public let day: CalendarDay
    /// Detail identities, retaining separate same-sport activities.
    public let sessions: [RecordedSessionReference]
    /// Distinct compact markers in `RecordedSport.allCases` order.
    public let recordedSports: [RecordedSport]

    public var isTrained: Bool { !sessions.isEmpty }

    public init(day: CalendarDay, sessions: [RecordedSessionReference]) {
        self.day = day
        self.sessions = sessions
        var sports = Set<RecordedSport>()
        for session in sessions {
            switch session {
            case .strengthSession, .strengthRecording: sports.insert(.strength)
            case .run: sports.insert(.running)
            case let .cardio(_, _, sport): sports.insert(sport)
            }
        }
        recordedSports = RecordedSport.allCases.filter { sports.contains($0) }
    }
}

extension TrainingRecord {
    /// Projects the existing resolved records into local days, excluding records that start after `through`.
    /// The lower bound is inclusive at the start of `from`'s calendar day.
    public func recordedDays(
        from: CalendarDay, through: Date, calendar: Calendar = .current
    ) -> [RecordedDay] {
        let lowerBound = from.startDate(in: calendar)
        var grouped: [CalendarDay: [RecordedSessionReference]] = [:]
        func include(_ date: Date, _ reference: RecordedSessionReference) {
            guard date >= lowerBound, date <= through else { return }
            grouped[CalendarDay(date, calendar: calendar), default: []].append(reference)
        }
        for session in sessions where session.isCompleted(through: through) {
            include(session.startedAt, .strengthSession(session.id))
        }
        for recording in recordings {
            include(recording.startedAt, .strengthRecording(source: recording.source, id: recording.id))
        }
        for run in runs {
            include(run.startedAt, .run(source: run.source, id: run.id))
        }
        for activity in cardio {
            include(
                activity.startedAt,
                .cardio(source: activity.source, id: activity.id, sport: activity.kind.recordedSport)
            )
        }
        return grouped.keys.sorted().map { RecordedDay(day: $0, sessions: grouped[$0] ?? []) }
    }

    /// Number of distinct days with a recorded training activity in the requested interval.
    public func trainedDayCount(
        from: CalendarDay, through: Date, calendar: Calendar = .current
    ) -> Int {
        recordedDays(from: from, through: through, calendar: calendar).count
    }
}
