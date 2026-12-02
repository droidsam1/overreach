import Domain
import Foundation

/// Lower-body strength work today or yesterday, for deciding whether to offer an unplanned run.
/// The defaults are `concurrent-lower-body-run` in the evidence register.
public enum LowerBodyLoad {
    public struct Settings: Sendable {
        /// Lower-body working sets from which yesterday's session counts as heavy.
        public var heavySets = 8
        /// A lower-body set at this RPE or higher makes the session heavy.
        public var heavyRPE = 9.0
        /// Whole calendar days after a heavy leg session from which soreness counts as lasting: 4 days is at least
        /// 72 h, when typical soreness has faded (`soreness-after-heavy-legs`, a heuristic).
        public var lingeringSorenessDays = 4
        /// Days after a heavy leg session on which soreness higher than the day before also suggests an easier day
        /// (`soreness-after-heavy-legs`, a heuristic).
        public var risingSorenessDay = 3

        public init() {}
    }

    public enum Level: Hashable, Sendable {
        case none
        /// Lower-body sets today.
        case today
        /// None today, but yesterday's session was heavy.
        case yesterdayHeavy
    }

    public static let evidence = EvidenceReference(key: "concurrent-lower-body-run", level: .heuristic)
    /// Soreness after heavy leg work usually peaks 24–72 h later and fades by about 72 h (ADR-0048).
    public static let sorenessEvidence = EvidenceReference(key: "soreness-after-heavy-legs", level: .heuristic)

    /// The last heavy lower-body session and how long ago it was.
    public struct HeavySession: Hashable, Sendable {
        public let day: CalendarDay
        /// Whole calendar days from `day` to today: 0 is today, 1 yesterday.
        public let daysSince: Int

        public init(day: CalendarDay, daysSince: Int) {
            self.day = day
            self.daysSince = daysSince
        }
    }

    public static func assess(
        sessions: [StrengthSession], exercises: [Exercise], now: Date, calendar: Calendar = .current,
        settings: Settings = .init()
    ) -> Level {
        let lower = Set(exercises.lazy.filter { $0.primaryMuscles.contains { $0.region == .lower } }.map(\.id))
        let today = CalendarDay(now, calendar: calendar)
        let yesterday = today.adding(days: -1, calendar: calendar)
        var level = Level.none
        for session in sessions where session.startedAt <= now {
            let day = CalendarDay(session.startedAt, calendar: calendar)
            guard day == today || day == yesterday else { continue }
            let sets = session.entries.filter { lower.contains($0.exerciseID) }.flatMap(\.sets).filter(\.isWorking)
            guard !sets.isEmpty else { continue }
            if day == today { return .today }
            let hard = sets.count >= settings.heavySets
                || sets.contains { ($0.rpe ?? 0) >= settings.heavyRPE }
            if hard { level = .yesterdayHeavy }
        }
        return level
    }

    /// The most recent session up to `now` that was heavy for the legs: `Settings.heavySets` or more lower-body
    /// working sets, or a lower-body working set at `Settings.heavyRPE` or higher (the same rule as `assess`).
    /// `nil` when there is none; the search is as old as the sessions given.
    public static func lastHeavy(
        sessions: [StrengthSession], exercises: [Exercise], now: Date, calendar: Calendar = .current,
        settings: Settings = .init()
    ) -> HeavySession? {
        let lower = Set(exercises.lazy.filter { $0.primaryMuscles.contains { $0.region == .lower } }.map(\.id))
        let today = CalendarDay(now, calendar: calendar)
        let heavy = sessions.filter { $0.startedAt <= now }.filter { session in
            let sets = session.entries.filter { lower.contains($0.exerciseID) }.flatMap(\.sets).filter(\.isWorking)
            return sets.count >= settings.heavySets || sets.contains { ($0.rpe ?? 0) >= settings.heavyRPE }
        }
        guard let last = heavy.max(by: { $0.startedAt < $1.startedAt }) else { return nil }
        let day = CalendarDay(last.startedAt, calendar: calendar)
        let days = calendar.dateComponents(
            [.day], from: day.startDate(in: calendar), to: today.startDate(in: calendar)
        ).day ?? 0
        return HeavySession(day: day, daysSince: max(0, days))
    }
}
