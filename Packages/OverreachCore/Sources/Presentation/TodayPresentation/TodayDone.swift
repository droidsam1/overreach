import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

/// The completed state of Today's hero.
public struct TodayDone: Hashable, Sendable {
    public enum SessionID: Hashable, Sendable {
        case strength(UUID)
        case recording(DataSourceKind, String)
        case run(DataSourceKind, String)
    }

    public struct Session: Identifiable, Hashable, Sendable {
        public let id: SessionID
        public let title: String
        public let startedAt: Date
        public let duration: String?
        public let sets: Int?
        public let volume: String?
        public let distance: String?
        public let pace: String?
        public let records: [String]

        init(
            id: SessionID, title: String, startedAt: Date, duration: String?, sets: Int? = nil,
            volume: String? = nil, distance: String? = nil, pace: String? = nil, records: [String] = []
        ) {
            self.id = id
            self.title = title
            self.startedAt = startedAt
            self.duration = duration
            self.sets = sets
            self.volume = volume
            self.distance = distance
            self.pace = pace
            self.records = records
        }
    }

    public struct NextSession: Hashable, Sendable {
        public let title: String
        public let detail: String?
    }

    public let title: String
    public let sessions: [Session]
    public let tomorrow: [NextSession]

    /// What kind of day it was, for the colour of the done hero.
    public enum Activity: Hashable, Sendable {
        case strength, run, rest
    }

    /// Rest when nothing was trained, the kind of the sessions when they all share one, `nil` for a mixed day.
    public var activity: Activity? {
        guard !sessions.isEmpty else { return .rest }
        let kinds = Set(sessions.map { session -> Activity in
            switch session.id {
            case .strength, .recording: .strength
            case .run: .run
            }
        })
        return kinds.count == 1 ? kinds.first : nil
    }
}

extension TodayDone {
    static func completedSessions(
        _ record: TrainingRecord, plannedRuns: [PlannedRun], strengthPlan: PlannedStrength? = nil,
        effortScale: EffortScale,
        today: ClosedRange<Date>, format: Format
    ) -> [Session] {
        let lifts = record.sessions.filter { today.contains($0.endedAt ?? $0.startedAt) }
        let recordings = record.recordings.filter { $0.durationSeconds.isFinite && today.contains($0.endedAt) }
        let matches = StrengthActivityMatching.match(sessions: lifts, activities: recordings)
        var sessions = lifts.map { lift in
            let early = strengthPlan.map { entry in
                entry.routineID != nil && entry.routineID == lift.routineID
                    && (entry.originalDay ?? entry.day) > entry.day
            } ?? false
            return strength(lift, record: record, effortScale: effortScale, format: format, early: early)
        }
        sessions += matches.unmatched.map { recording in
            Session(
                id: .recording(recording.source, recording.id), title: completed(L10n.text("Strength workout")),
                startedAt: recording.startedAt, duration: SessionReport.durationText(recording.durationSeconds),
                sets: recording.totalSets.flatMap { $0 > 0 ? $0 : nil }
            )
        }
        var runs = record.runs
        for planned in plannedRuns {
            guard let completion = planned.completion, !runs.contains(where: completion.matches) else { continue }
            runs.append(RunActivity(
                id: completion.activityID, source: completion.source, name: planned.purpose.displayName,
                startedAt: completion.startedAt, durationSeconds: completion.durationSeconds,
                distanceMeters: completion.distanceMeters ?? 0
            ))
        }
        sessions += runs.filter {
            $0.durationSeconds.isFinite && today.contains($0.startedAt.addingTimeInterval($0.durationSeconds))
        }.map { activity in
            let early = plannedRuns.contains { entry in
                (entry.originalDay ?? entry.day) > entry.day && entry.completion?.matches(activity) == true
            }
            return run(activity, format: format, early: early)
        }
        return sessions.sorted { $0.startedAt > $1.startedAt }
    }

    private static func strength(
        _ session: StrengthSession, record: TrainingRecord, effortScale: EffortScale, format: Format, early: Bool
    ) -> Session {
        let historyStart = session.startedAt.addingTimeInterval(-ProgressionTargets.historyWindow)
        let review = SessionReviewer.review(
            session, targets: [:], history: record.sessions.filter { $0.startedAt >= historyStart },
            exercises: record.exercises, settings: record.settings,
            routine: record.routines.first { $0.id == session.routineID }, weightUnit: format.weightUnit
        )
        let report = SessionReport(review: review, effortScale: effortScale, format: format)
        return Session(
            id: .strength(session.id), title: completed(report.title, early: early), startedAt: session.startedAt,
            duration: report.duration, sets: report.workingSets, volume: report.volume, records: report.achievements
        )
    }

    private static func run(_ activity: RunActivity, format: Format, early: Bool) -> Session {
        let meters = activity.distanceMeters
        let distance = meters.isFinite && meters > 0 ? format.number(meters / 1_000, maxFractionDigits: 3) + " km" : nil
        let pace = activity.paceSecondsPerKm.flatMap { Int(exactly: $0.rounded()) }
        return Session(
            id: .run(activity.source, activity.id), title: completed(activity.name ?? L10n.text("Run"), early: early),
            startedAt: activity.startedAt, duration: SessionReport.durationText(activity.durationSeconds),
            distance: distance, pace: pace.flatMap { $0 > 0 ? format.minutesAndSeconds($0) + " /km" : nil }
        )
    }

    private static func completed(_ title: String, early: Bool = false) -> String {
        early ? L10n.format("{1} completed early", title) : L10n.format("{1} completed", title)
    }

    static func outlook(
        goal: TrainingGoal?, today: CalendarDay, routines: [Routine], format: Format, calendar: Calendar
    ) -> [NextSession] {
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let strength = (goal?.scheduledStrength ?? []).filter { $0.day == tomorrow }.map { assignment in
            let routine = routines.first { $0.id == assignment.routineID }
            guard let routine else {
                return NextSession(title: assignment.displayName(routineName: nil), detail: nil)
            }
            return NextSession(title: L10n.text("Strength"), detail: routine.name)
        }
        let scheduled = (goal?.scheduledRuns ?? []).filter { $0.day == tomorrow && !$0.isPostponed }
        let runs = scheduled.filter { $0.purpose != .rest && $0.completion == nil }
        let finishedEarly = scheduled.compactMap(\.completion).contains {
            CalendarDay($0.startedAt, calendar: calendar) < tomorrow
        }
        let movedRun = goal?.scheduledRuns.contains {
            $0.originalDay == tomorrow && $0.day == today && $0.completion != nil
        } == true
        let movedLift = goal?.scheduledStrength.contains { $0.originalDay == tomorrow && $0.day == today } == true
        if strength.isEmpty && runs.isEmpty && (finishedEarly || movedRun || movedLift) {
            return [NextSession(title: L10n.text("No workout scheduled"), detail: nil)]
        }
        return strength + runs.map { run in
            let title = run.racePriority?.displayName ?? run.purpose.displayName
            return NextSession(title: title, detail: run.plannedTotals(format: format))
        }
    }
}
