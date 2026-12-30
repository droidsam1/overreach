import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

private struct ProfileChangedMeanwhile: Error {}

extension PlanModel {
    public var upcomingRunningEntries: [RunningCalendarRow] {
        let today = CalendarDay(clock(), calendar: calendar)
        let warnings = sessionCeilingWarnings
        return (profile.goal?.scheduledRuns ?? []).filter { $0.day >= today }.sorted { $0.day < $1.day }
            .map { calendarRow(for: $0, isPast: false, exceedsCeiling: warnings[$0.id] != nil) }
    }

    public var pastRunningEntries: [RunningCalendarRow] {
        let today = CalendarDay(clock(), calendar: calendar)
        return (profile.goal?.scheduledRuns ?? []).filter { $0.day < today }.sorted { $0.day > $1.day }
            .map { calendarRow(for: $0, isPast: true) }
    }

    public func editRunningEntry(_ entry: PlannedRun? = nil) -> RunningCalendarDraft {
        errorMessage = nil
        // A new run is not proposed for today once training or tired legs hold back an unplanned one (ADR-0035).
        let now = clock()
        let day = dayTraining.holdsBackUnplannedRun
            ? CalendarDay(now, calendar: calendar).adding(days: 1, calendar: calendar).startDate(in: calendar) : now
        return RunningCalendarDraft(entry: entry, today: day, calendar: calendar)
    }

    public func reviewRunMove(_ original: PlannedRun, to day: CalendarDay) -> RunningCalendarDraft {
        var draft = editRunningEntry(original)
        draft.moveOriginal = original
        draft.date = day.startDate(in: calendar)
        return draft
    }

    public func saveRunningEntry(_ draft: RunningCalendarDraft) async -> Bool {
        guard draft.canSave else { return false }
        let entry = draft.scheduledEntry(calendar: calendar)
        let saved = await updateRunningCalendar(
            id: draft.id, entry: entry, isNew: draft.isNew, moveOriginal: draft.moveOriginal
        )
        if saved, entry.day == CalendarDay(clock(), calendar: calendar) { await load() }
        return saved
    }

    public func removeRunningEntry(_ id: UUID) async -> Bool {
        await updateRunningCalendar(id: id, entry: nil, isNew: false)
    }

    public func runningCompletionChoices(for draft: RunningCalendarDraft) async -> [RunningCompletionChoice] {
        let selectedDay = CalendarDay(draft.date, calendar: calendar)
        let now = clock()
        let start = selectedDay.adding(days: -2, calendar: calendar).startDate(in: calendar)
        let end = min(now, selectedDay.adding(days: 2, calendar: calendar).startDate(in: calendar))
        let saved = draft.completion.map {
            RunningCompletionChoice(completion: $0, title: L10n.text("Linked run"))
        }
        guard start <= now else { return [] }
        let activities = await SourceReader(sources: runSources).readRuns(
            from: start, to: end, choices: activityMatchChoices().runs
        ).activities
        let otherLinks = (profile.goal?.scheduledRuns ?? []).filter { $0.id != draft.id }.compactMap(\.completion)
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .weekday().day().month(.abbreviated).hour().minute()
        let choices = activities.filter { activity in
            NearbyRunMatching.acceptsDate(activity.startedAt, for: selectedDay, purpose: draft.purpose,
                                          calendar: calendar)
                && activity.durationSeconds.isFinite && activity.durationSeconds >= 0
                && activity.startedAt.addingTimeInterval(activity.durationSeconds) <= now
                && !otherLinks.contains { $0.matches(activity) }
                && !(draft.completion?.matches(activity) ?? false)
        }.map { activity in
            let title = (activity.name ?? L10n.text("Run")) + " · " + activity.startedAt.formatted(style)
            return RunningCompletionChoice(completion: PlannedRunCompletion(activity), title: title)
        }
        return (saved.map { [$0] } ?? []) + choices
    }

    private func calendarRow(for entry: PlannedRun, isPast: Bool, exceedsCeiling: Bool = false) -> RunningCalendarRow {
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year()
        let status: String?
        if let completion = entry.completion {
            let recordedDay = CalendarDay(completion.startedAt, calendar: calendar)
            status = recordedDay == entry.day ? recordedRunStatus(on: recordedDay)
                : L10n.format("Completed on {1}", completion.startedAt.formatted(style))
        } else if entry.isPostponed {
            status = L10n.text("Postponed")
        } else if isPast, entry.purpose != .rest {
            status = L10n.text("No recorded run linked")
        } else if entry.isAdjusted {
            status = L10n.text("Rescheduled")
        } else {
            status = nil
        }
        let increase = SessionCeiling.Settings().increaseFraction.formatted(.percent)
        let ceiling = exceedsCeiling ? L10n.format("More than {1} over your longest recent run", increase) : nil
        return RunningCalendarRow(entry: entry, date: entry.day.startDate(in: calendar).formatted(style),
                                  title: entry.calendarTitle(), status: status, ceilingWarning: ceiling)
    }

    private func updateRunningCalendar(
        id: UUID, entry: PlannedRun?, isNew: Bool, moveOriginal: PlannedRun? = nil
    ) async -> Bool {
        guard showsRunningCalendar else { return false }
        return await updateCalendar { goal in
            guard goal.running != nil else { return false }
            var schedule = goal.scheduledRuns
            let index = schedule.firstIndex { $0.id == id }
            if let entry {
                if let original = moveOriginal,
                   !canApplyRunMove(original, updated: entry, goal: goal) {
                    errorMessage = L10n.text("Your schedule has changed. Review the current plan and try again.")
                    return false
                }
                // An edit prepared against an entry that was removed cannot recreate it.
                guard isNew == (index == nil), canSchedule(entry, among: schedule) else { return false }
                if let index {
                    let existing = schedule[index]
                    let unlinked = existing.completion != nil && entry.completion == nil
                    schedule[index] = unlinked || existing.skipsAutomaticLink == true
                        ? entry.skippingAutomaticLink() : entry
                } else {
                    schedule.append(entry)
                }
            } else {
                guard let index else { return true }
                schedule.remove(at: index)
            }
            goal.setRunningSchedule(schedule)
            return true
        }
    }

    private func canApplyRunMove(_ original: PlannedRun, updated: PlannedRun, goal: TrainingGoal) -> Bool {
        let today = CalendarDay(clock(), calendar: calendar)
        guard original.day == today, goal.scheduledRuns.contains(original),
              updated.day > today, updated.completion == nil, !updated.isPostponed else { return false }
        return EasyRunAdvisor.canReschedule(original, to: updated.day, goal: goal, calendar: calendar)
    }

    func updateCalendar(_ change: (inout TrainingGoal) -> Bool) async -> Bool {
        guard showsHybridCalendar, !isSavingProfile else { return false }
        isSavingProfile = true
        defer { isSavingProfile = false }
        let attempt = DiagnosticAttempt(.planSchedule, sink: diagnostics)
        do {
            // `change` needs this model, so it runs here and commits only if nobody wrote meanwhile.
            while true {
                try Task.checkCancellation()
                let read = try await profiles.profile()
                var updated = read
                guard var goal = updated.goal, goal.kind == .hybrid, change(&goal) else {
                    await attempt.finish(.failed(reason: .conflict))
                    return false
                }
                updated.goal = goal
                do {
                    try await profiles.updateProfile { [updated] stored in
                        guard stored == read else { throw ProfileChangedMeanwhile() }
                        stored = updated
                    }
                } catch is ProfileChangedMeanwhile {
                    continue
                }
                savedChangeCount += 1
                profile = updated
                errorMessage = nil
                await attempt.finish(.succeeded)
                return true
            }
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not save your plan. Try again.")
            return false
        }
    }

    private func canSchedule(_ entry: PlannedRun, among entries: [PlannedRun]) -> Bool {
        if entry.isPostponed { return true }
        let others = entries.filter { $0.id != entry.id && !$0.isPostponed }
        if others.contains(where: { $0.day == entry.day && ($0.purpose == .rest || entry.purpose == .rest) }) {
            errorMessage = L10n.text("A running rest day must be the only entry on that date.")
            return false
        }
        if let completion = entry.completion {
            guard NearbyRunMatching.acceptsDate(completion.startedAt, for: entry.day,
                                               purpose: entry.purpose, calendar: calendar),
                  completion.durationSeconds.isFinite, completion.durationSeconds >= 0,
                  completion.startedAt.addingTimeInterval(completion.durationSeconds) <= clock() else {
                errorMessage = L10n.text("Choose a completed run within the allowed dates.")
                return false
            }
            if others.compactMap(\.completion).contains(where: { $0.matches(completion) }) {
                errorMessage = L10n.text("That run is already linked to another entry.")
                return false
            }
        }
        return true
    }
}
