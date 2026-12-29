import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

extension TodayModel {
    var showsWeeklyStrengthCompletion: Bool {
        calendarWeekStrengthTargetMet == true && heroTrainingAction == .rest && readinessLevel != .red
    }

    var offeredBlockStrength: PendingBlockStrength? {
        guard case let .startStrength(routine) = nextAction, pendingBlockStrength?.routine.id == routine.id
        else { return nil }
        return pendingBlockStrength
    }

    /// Days from `today` to the end of an accepted deload week.
    private func deloadDays(from today: CalendarDay) -> Set<CalendarDay> {
        guard case let .inProgress(lastDay, _)? = deloadAdvice?.state else { return [] }
        let last = CalendarDay(lastDay, calendar: calendar)
        var days: Set<CalendarDay> = []
        var day = today
        while day <= last, days.count < 14 {
            days.insert(day)
            day = day.adding(days: 1, calendar: calendar)
        }
        return days
    }

    /// The "Your week" card: this week's days, progress and today's session. `nil` without a plan or any training.
    public var yourWeek: TodayWeek? {
        let detail = strengthOption.map { option in
            [L10n.format("Exercises: {1}", option.exerciseRows.count), option.exerciseRows.first.map {
                "\($0.title) \($0.suggestion)"
            }].compactMap { $0 }.joined(separator: " · ")
        }
        return TodayWeek.make(
            weekProgress,
            today: .init(
                strength: scheduledStrengthToday, strengthDetail: detail?.isEmpty == false ? detail : nil,
                strengthMinutes: usualStrengthMinutes,
                runs: scheduledRunsToday, adjustedRun: runningOption?.adjustment,
                runWindowDays: Set(runWindows.lazy.filter { $0.quality != .avoid }.map(\.day))
            ),
            completedSessions: completedWeekSessions,
            plannedOccurrences: plannedWeekOccurrences,
            recordedDays: recordedDaysThisWeek, cardio: recordedCardioThisWeek,
            calendar: calendar, format: format, strengthAvailable: calendarWeekStrengthTargetMet != nil
        )
    }

    func loadBlockStrength(
        _ assessment: StrengthPlanningAssessment.BlockStrength, schedule: [PlannedStrength], today: CalendarDay
    ) -> Bool {
        guard !schedule.contains(where: { $0.day == today }) else { return false }
        strengthTargetMet = assessment.targetMet || calendarWeekStrengthTargetMet == true
        let candidate = assessment.pending
        let isBooked = candidate?.isScheduled(in: schedule, from: today) == true
        let unavailable = isBooked || candidate?.isEligible(on: today) == false
        pendingBlockStrength = unavailable ? nil : candidate
        return unavailable
    }

    private func strengthPlanningAssessment(
        goal: TrainingGoal?, profile: AthleteProfile?, currentBlock: TrainingBlock?,
        snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) -> StrengthPlanningAssessment.CalendarAnswer {
        completedWeekSessions = completedWeekReviewRows(goal: goal, snapshot: snapshot, now: now)
        plannedWeekOccurrences = plannedWeekReviewRows(goal: goal, snapshot: snapshot, now: now)
        let cardioDays = Set(recordedCardioThisWeek.map { CalendarDay($0.startedAt, calendar: calendar) })
        return StrengthPlanningAssessment.calendar(
            .init(
                strength: goal?.scheduledStrength ?? [], runs: goal?.scheduledRuns ?? [],
                sessions: snapshot.allSessions, recordedRuns: snapshot.record.runs,
                restDays: profile?.restDays ?? [], deloadDays: deloadDays(from: CalendarDay(now, calendar: calendar)),
                currentBlock: currentBlock,
                blockPeriodEnd: currentBlock.flatMap {
                    PlanSchedule.effectiveEnd(of: $0, among: profile?.declaredBlocks ?? [], calendar: calendar)
                }, recordedCardioDays: cardioDays, declaredBlocks: profile?.declaredBlocks,
                calendar: calendar
            ), now: now, sessionsAvailable: !snapshot.sessionsFailed, calendar: calendar
        )
    }

    private func completedWeekReviewRows(
        goal: TrainingGoal?, snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) -> [TodayCompletedSession] {
        TodayWeekCompletedSessions.make(goal: goal, snapshot: snapshot, now: now, calendar: calendar)
    }

    private func plannedWeekReviewRows(
        goal: TrainingGoal?, snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) -> [TodayPlannedOccurrence] {
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now)
        let dateStyle = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).day().month(.abbreviated)
        let strengthSchedule = goal?.scheduledStrength ?? []
        let exerciseNames = Exercise.displayNames(snapshot.record.exercises)
        let strengthOccurrences: [(CalendarDay, TodayPlannedOccurrence)] = strengthSchedule.compactMap { entry in
            guard let weekInterval, entry.day.startDate(in: calendar) >= weekInterval.start,
                  entry.day.startDate(in: calendar) < weekInterval.end, let routineID = entry.routineID else {
                return nil
            }
            let completed = snapshot.allSessions.first { session in
                session.routineID == routineID && CalendarDay(session.startedAt, calendar: calendar) == entry.day
                    && session.isCompleted(through: now)
            }
            let routine = snapshot.record.routines.first { $0.id == routineID }
            let title = entry.displayName(routineName: routine?.name)
            let names = routine?.exerciseIDs.compactMap { exerciseNames[$0] } ?? []
            let detail = names.isEmpty ? nil : L10n.format("Exercises: {1}", names.joined(separator: " · "))
            return (entry.day, TodayPlannedOccurrence(
                id: entry.id, title: title, date: entry.day.startDate(in: calendar).formatted(dateStyle),
                status: completed == nil ? nil : L10n.text("Completed"), detail: detail, reference: .strength(entry)
            ))
        }
        let runOccurrences: [(CalendarDay, TodayPlannedOccurrence)] = (goal?.scheduledRuns ?? []).compactMap { entry in
            guard let weekInterval, entry.day.startDate(in: calendar) >= weekInterval.start,
                  entry.day.startDate(in: calendar) < weekInterval.end, entry.purpose != .rest,
                  !entry.isPostponed else { return nil }
            let title = entry.calendarTitle(format: format)
            return (entry.day, TodayPlannedOccurrence(
                id: entry.id, title: title, date: entry.day.startDate(in: calendar).formatted(dateStyle),
                status: entry.completion == nil ? nil : L10n.text("Completed"), reference: .run(entry)
            ))
        }
        return (strengthOccurrences + runOccurrences).sorted { $0.0 < $1.0 }.map(\.1)
    }

    func strengthPlanningAnswers(
        goal: TrainingGoal?, profile: AthleteProfile?, currentBlock: TrainingBlock?,
        snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) -> (calendar: StrengthPlanningAssessment.CalendarAnswer, block: StrengthPlanningAssessment.BlockStrength) {
        let calendarAnswer = strengthPlanningAssessment(
            goal: goal, profile: profile, currentBlock: currentBlock, snapshot: snapshot, now: now
        )
        let blockAnswer = StrengthPlanningAssessment.block(
            in: currentBlock, routines: snapshot.record.routines, targetSessions: snapshot.allSessions,
            rotationSessions: snapshot.record.sessions, now: now,
            sessionsAvailable: !snapshot.sessionsFailed, calendar: calendar
        )
        return (calendarAnswer, blockAnswer)
    }

    func loadWeekProgress(_ assessment: StrengthPlanningAssessment.CalendarAnswer) {
        weekProgress = assessment.progress
        calendarWeekStrengthTargetMet = assessment.strength.targetMet
    }

    func updateCompletedSessions(
        record: TrainingRecord, runs: [PlannedRun], lift: PlannedStrength?, profile: AthleteProfile?, now: Date
    ) {
        completedSessions = TodayDone.completedSessions(
            record, plannedRuns: runs, strengthPlan: lift, effortScale: profile?.effortScale ?? .rpe,
            today: calendar.startOfDay(for: now)...now, format: format
        )
    }

    /// Records today as a deliberate rest. The hero then shows a calm confirmation (ADR-0041, rule 7).
    public func logRest(now: Date = .now) async {
        await setRest(true, now: now)
    }

    public func undoRest(now: Date = .now) async {
        await setRest(false, now: now)
    }

    private func setRest(_ rest: Bool, now: Date) async {
        guard let profiles else { return }
        let today = CalendarDay(now, calendar: calendar)
        do {
            try await profiles.updateProfile { profile in
                if rest { profile.logRest(on: today) } else { profile.undoRest(on: today) }
            }
        } catch {
            choiceFailed { [weak self] in await self?.setRest(rest, now: now) }
            return
        }
        choiceSaved()
        restLoggedToday = rest
    }
}
