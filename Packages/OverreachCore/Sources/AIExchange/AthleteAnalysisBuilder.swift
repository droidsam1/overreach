import Analytics
import Domain
import Foundation

/// Builds `overreach.analysis` v1 from a selected context (ADR-0055). Pure and deterministic: the same context, day and
/// calendar give the same analysis. It reads only the context, so it respects the athlete's selection.
public enum AthleteAnalysisBuilder {
    /// - Parameters:
    ///   - asOf: the last day analysed; the context's last day when absent.
    ///   - calendar: assigns timed records to days and gives the first day of the week.
    ///   - sharedGroups: the health groups the athlete shared, when known; it tells withheld data from data never
    ///     recorded.
    public static func build(
        _ pack: ContextPack, asOf: CalendarDay? = nil, calendar: Calendar,
        sharedGroups: Set<ContextMetricGroup>? = nil
    ) -> AthleteAnalysis {
        let records = AthleteAnalysisRecords(pack, calendar: calendar)
        let periodStart = PlanImporter.day(pack.period.from)
        let periodEnd = PlanImporter.day(pack.period.to)
        let last = asOf ?? periodEnd ?? CalendarDay(pack.generatedAt, calendar: calendar)
        let covered: (CalendarDay) -> Bool = { day in
            day <= last && periodStart.map { day >= $0 } ?? false && periodEnd.map { day <= $0 } ?? false
        }
        let calendarWeeks = weeks(ending: last, count: AthleteAnalysis.windowWeeks.max() ?? 24, calendar: calendar)
        let context = Context(
            pack: pack, records: records, asOf: last, calendar: calendar, covered: covered, shared: sharedGroups,
            blocks: pack.athlete.declaredBlocks.compactMap(AthleteAnalysisRecords.block).sorted { $0.start < $1.start }
        )
        let weekRows = calendarWeeks.map(context.week)
        return AthleteAnalysis(
            producer: .init(name: pack.app.name, version: pack.app.version),
            source: .init(format: pack.format, version: pack.version, generatedAt: pack.generatedAt,
                          period: pack.period),
            asOf: last.description,
            timeZone: timeZoneName(calendar.timeZone),
            weekStart: weekdayName(calendar.firstWeekday),
            sharedGroups: sharedGroups.map { groups in
                ContextMetricGroup.allCases.filter(groups.contains).map(groupName)
            },
            weeks: weekRows,
            windows: AthleteAnalysis.windowWeeks.map { count in
                context.window(Array(zip(calendarWeeks, weekRows).suffix(count)))
            },
            plan: context.plan()
        )
    }

    // MARK: - Calendar

    struct CalendarWeek {
        let start: CalendarDay
        /// The last day counted: the week's last day or `asOf`.
        let end: CalendarDay
        let days: [CalendarDay]
    }

    static func weeks(ending last: CalendarDay, count: Int, calendar: Calendar) -> [CalendarWeek] {
        let weekday = calendar.component(.weekday, from: last.startDate(in: calendar))
        let current = last.adding(days: -((weekday - calendar.firstWeekday + 7) % 7), calendar: calendar)
        return (0..<count).reversed().map { offset in
            let start = current.adding(days: -7 * offset, calendar: calendar)
            let days = (0..<7).map { start.adding(days: $0, calendar: calendar) }.filter { $0 <= last }
            return CalendarWeek(start: start, end: days.last ?? start, days: days)
        }
    }

    /// The zone's identifier; `UTC` for the zero-offset zone, which Foundation names `GMT` on some platforms.
    static func timeZoneName(_ zone: TimeZone) -> String {
        ["GMT", "UTC", "Etc/UTC", "Etc/GMT"].contains(zone.identifier) ? "UTC" : zone.identifier
    }

    static func weekdayName(_ weekday: Int) -> String {
        let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        return names.indices.contains(weekday - 1) ? names[weekday - 1] : "monday"
    }

    static func groupName(_ group: ContextMetricGroup) -> String {
        switch group {
        case .sleep: "sleep"
        case .heart: "heart"
        case .recovery: "recovery"
        case .load: "load"
        case .movement: "movement"
        case .personal: "personal"
        }
    }

    static func rounded(_ value: Double, places: Int = 1) -> Double {
        ContextPackBuilder.rounded(value, places: places)
    }

    static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}

// MARK: - Weeks

extension AthleteAnalysisBuilder {
    struct Context {
        let pack: ContextPack
        let records: AthleteAnalysisRecords
        let asOf: CalendarDay
        let calendar: Calendar
        let covered: (CalendarDay) -> Bool
        let shared: Set<ContextMetricGroup>?
        let blocks: [TrainingBlock]

        func sessions(in days: Set<CalendarDay>) -> [AthleteAnalysisRecords.Session] {
            records.sessions.filter { days.contains($0.day) }
        }

        func runs(in days: Set<CalendarDay>) -> [AthleteAnalysisRecords.Run] {
            records.runs.filter { days.contains($0.day) }
        }

        func week(_ week: CalendarWeek) -> AthleteAnalysis.Week {
            let days = Set(week.days.filter(covered))
            var row = AthleteAnalysis.Week(
                start: week.start.description, end: week.end.description, coveredDays: days.count,
                partial: days.count < 7, planned: planned(week)
            )
            guard !days.isEmpty else { return row }
            let sessions = sessions(in: days)
            let runs = runs(in: days)
            let load = sessionLoad(sessions)
            row.strengthSessions = sessions.count
            row.runs = runs.count
            row.activities = sessions.count + runs.count
            row.trainingDays = Set(sessions.map(\.day) + runs.map(\.day)).count
            row.workingSets = sessions.reduce(0) { $0 + $1.value.entries.flatMap(\.sets).filter(\.isWorking).count }
            row.effectiveSets = rounded(muscleVolume(sessions).values.reduce(0) { $0 + $1.total })
            row.runDistanceMeters = rounded(runs.reduce(0) { $0 + $1.value.distanceMeters }, places: 0)
            row.sessionLoad = load.sessions > 0 ? rounded(load.total, places: 0) : nil
            row.sessionLoadSessions = load.sessions
            return row
        }

        /// Session RPE × minutes for sessions with both (`weekly-load-change`).
        func sessionLoad(_ sessions: [AthleteAnalysisRecords.Session]) -> (total: Double, sessions: Int) {
            sessions.reduce((0, 0)) { result, session in
                guard let rpe = session.value.sessionRPE, let seconds = session.value.durationSeconds, seconds > 0
                else { return result }
                return (result.0 + rpe * seconds / 60, result.1 + 1)
            }
        }

        private func planned(_ week: CalendarWeek) -> AthleteAnalysis.Planned? {
            var planned = AthleteAnalysis.Planned()
            let block = blocks.last { block in
                block.start <= week.end && block.end(calendar: calendar).map { week.start < $0 } ?? true
            }
            if let block {
                planned.requiredStrengthSessions = block.requiredSessionsPerWeek
                planned.maximumStrengthSessions = block.maxSessionsPerWeek ?? block.plannedSessionsPerWeek
            }
            let lastDay = week.start.adding(days: 6, calendar: calendar)
            let schedule = (pack.athlete.goal?.runningSchedule ?? []).filter { entry in
                // As in week progress: a rest day is not a run, and a postponed one is no longer due.
                guard entry.purpose != PlannedRun.Purpose.rest.rawValue, entry.postponed != true else { return false }
                return PlanImporter.day(entry.day).map { $0 >= week.start && $0 <= lastDay } ?? false
            }
            if !schedule.isEmpty {
                let required = schedule.filter { $0.optional != true }
                let optional = schedule.filter { $0.optional == true }
                planned.requiredRuns = required.count
                planned.optionalRuns = optional.count
                planned.completedRequiredRuns = required.filter { $0.completed == true }.count
                planned.completedOptionalRuns = optional.filter { $0.completed == true }.count
            }
            return planned == AthleteAnalysis.Planned() ? nil : planned
        }

        func plan() -> AthleteAnalysis.Plan? {
            var goal = pack.athlete.goal
            let upcoming = goal?.runningSchedule?.filter { PlanImporter.day($0.day).map { $0 >= asOf } ?? false }
            goal?.runningSchedule = nil
            let active = pack.athlete.declaredBlocks.filter { block in
                guard let domain = AthleteAnalysisRecords.block(block) else { return false }
                return domain.start <= asOf && domain.end(calendar: calendar).map { asOf < $0 } ?? true
            }.max { $0.start < $1.start }
            guard goal != nil || active != nil || upcoming?.isEmpty == false else { return nil }
            return .init(goal: goal, activeBlock: active, upcomingRuns: upcoming?.isEmpty == false ? upcoming : nil)
        }
    }
}
