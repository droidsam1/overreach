import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

extension PlanModel {
    public func strengthRoutineOptions(for draft: StrengthCalendarDraft) -> [Option<UUID>] {
        var options = availableRoutines.map { Option(value: $0.id, name: $0.name) }
        if let id = draft.routineID, !options.contains(where: { $0.value == id }) {
            options.append(Option(value: id, name: L10n.text("Scheduled routine unavailable")))
        }
        return options
    }

    public var pendingRotationSummary: String? {
        pendingRotationName.map { L10n.format("Next in your rotation: {1}", $0) }
    }

    public var upcomingCalendarRows: [HybridCalendarRow] {
        calendarRows(runs: showsRunningCalendar ? upcomingRunningEntries : [], isPast: false)
    }

    public var pendingBlockStrength: PendingBlockStrengthRow? {
        let today = CalendarDay(clock(), calendar: calendar)
        guard let candidate = blockStrengthCandidate, candidate.week.contains(today),
              !candidate.isScheduled(in: profile.goal?.scheduledStrength ?? [], from: today) else { return nil }
        return PendingBlockStrengthRow(candidate, calendar: calendar)
    }

    func makePendingBlockStrengthCandidate(
        block: TrainingBlock?, routines: [Routine], sessions: [StrengthSession],
        rotationSessions: [StrengthSession], now: Date
    ) -> PendingBlockStrength? {
        StrengthPlanningAssessment.block(
            in: block, routines: routines, targetSessions: sessions,
            rotationSessions: rotationSessions, now: now, calendar: calendar
        ).pending
    }

    public var pastCalendarRows: [HybridCalendarRow] {
        calendarRows(runs: showsRunningCalendar ? pastRunningEntries : [], isPast: true)
    }

    public func calendarRows(inWeekStarting start: Date) -> [HybridCalendarRow] {
        let interval = calendar.dateInterval(of: .weekOfYear, for: start)
        let weekStart = interval?.start ?? start
        let weekEnd = interval?.end ?? calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
        return (upcomingCalendarRows + pastCalendarRows).filter { row in
            let date = row.day.startDate(in: calendar)
            return date >= weekStart && date < weekEnd
        }
    }

    public func isCurrentCalendarWeek(_ start: Date) -> Bool {
        calendar.compare(start, to: now, toGranularity: .weekOfYear) == .orderedSame
    }

    public func occurrenceDetail(for row: HybridCalendarRow) -> String? {
        guard case let .strength(strength) = row else { return nil }
        return occurrenceDetail(for: strength.entry)
    }

    public func occurrenceDetail(for strength: PlannedStrength) -> String? {
        guard let routineID = strength.routineID,
              let routine = availableRoutines.first(where: { $0.id == routineID }) else { return nil }
        let names = routine.exerciseIDs.compactMap { exerciseNames[$0] }
        guard !names.isEmpty else { return nil }
        return L10n.format("Exercises: {1}", names.joined(separator: " · "))
    }

    struct SettingsRead {
        let values: [UUID: ProgressionSettings]
        let loaded: Bool
        let cancelled: Bool
    }

    func analysisSettings() async -> SettingsRead {
        do { let values = try await progression.allProgressionSettings()
            return SettingsRead(values: values, loaded: true, cancelled: false) } catch {
            errorMessage = L10n.text("Some exercise settings could not be read, so this analysis may be incomplete.")
            return SettingsRead(values: [:], loaded: false, cancelled: error is CancellationError || Task.isCancelled)
        }
    }

    func analysisRoutines() async throws -> [Routine] {
        try await routines?.allRoutines() ?? []
    }

    public func loadCalendarRoutines() async {
        guard let routines else { availableRoutines = []; return }
        let attempt = DiagnosticAttempt(.routineLoad, sink: diagnostics)
        do {
            availableRoutines = try await routines.allRoutines()
            await attempt.finish(.succeeded)
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not load your routines.")
        }
    }

    public func editStrengthEntry(_ entry: PlannedStrength? = nil) -> StrengthCalendarDraft {
        errorMessage = nil
        return StrengthCalendarDraft(entry: entry, today: clock(), calendar: calendar)
    }

    public func canSaveStrengthEntry(_ draft: StrengthCalendarDraft) -> Bool {
        !isSavingProfile && (draft.routineID.map { id in availableRoutines.contains { $0.id == id } } ?? true)
    }

    public func saveStrengthEntry(_ draft: StrengthCalendarDraft) async -> Bool {
        guard canSaveStrengthEntry(draft) else { return false }
        let day = CalendarDay(draft.date, calendar: calendar)
        return await updateCalendar { goal in
            var schedule = goal.scheduledStrength
            let index = schedule.firstIndex { $0.id == draft.id }
            let entry = assignment(draft, on: day, replacing: index.map { schedule[$0] })
            guard draft.isNew == (index == nil) else { return false }
            guard !schedule.contains(where: { $0.day == day && $0.id != entry.id }) else {
                errorMessage = L10n.text("There is already a strength entry on this date.")
                return false
            }
            if let index { schedule[index] = entry } else { schedule.append(entry) }
            goal.setStrengthSchedule(schedule)
            return true
        }
    }

    public func removeStrengthEntry(_ id: UUID) async -> Bool {
        await updateCalendar { goal in
            goal.setStrengthSchedule(goal.scheduledStrength.filter { $0.id != id })
            return true
        }
    }

    private func calendarRows(runs: [RunningCalendarRow], isPast: Bool) -> [HybridCalendarRow] {
        let today = CalendarDay(clock(), calendar: calendar)
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year()
        let strength = (profile.goal?.scheduledStrength ?? []).filter { ($0.day < today) == isPast }.map { entry in
            let name = availableRoutines.first { $0.id == entry.routineID }?.name
            let date = entry.day.startDate(in: calendar).formatted(style)
            let row = StrengthCalendarRow(entry: entry, date: date, title: entry.displayName(routineName: name))
            return HybridCalendarRow.strength(row)
        }
        return (strength + runs.map(HybridCalendarRow.run)).sorted { isPast ? $0.day > $1.day : $0.day < $1.day }
    }
}
