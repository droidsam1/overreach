import Domain
import Foundation

/// Context for the first week after an explicitly confirmed road marathon. This is a coaching review window,
/// not a recovery deadline or clearance to train hard.
public enum PostMarathonReturn {
    public static let evidence = EvidenceReference(key: "post-marathon-easy-return", level: .heuristic)

    public enum Option: Hashable, Sendable {
        case comfortableWalkOrRest
        case familiarEasy(minutes: Int?)
        case restDay
    }

    public enum Conflict: Hashable, Sendable {
        case hardRun(id: UUID, day: CalendarDay, purpose: PlannedRun.Purpose)
        case lowerBodyStrength(id: UUID, day: CalendarDay)
    }

    public enum Alternative: Hashable, Sendable { case easier, postpone }
    public struct StrengthChange: Hashable, Sendable {
        public let id: UUID
        public let day: CalendarDay
        public let before: PlannedStrength
        public let after: PlannedStrength
    }

    public struct Assessment: Hashable, Sendable {
        public let finishDay: CalendarDay
        public let dayNumber: Int
        public let elapsedHours: Double
        public let familiarEasyMinutes: Int?
        public let explicitRestDays: Set<CalendarDay>
        public let finishTimingKnown: Bool
        public let options: [Option]
        public let conflicts: [Conflict]
        public let evidence: EvidenceReference
    }

    private struct ReturnContext {
        let runs: [RunActivity]
        let finishDay: CalendarDay
        let finish: Date
        let dayNumber: Int
        let elapsedHours: Double
        let familiarEasyMinutes: Int?
        let today: CalendarDay
        let calendar: Calendar
    }

    public struct Inputs: Sendable {
        public var goal: TrainingGoal
        public var runs: [RunActivity]
        public var checkIns: [CheckIn]
        public var sessions: [StrengthSession]
        public var routines: [Routine]
        public var exercises: [Exercise]
        public var restDays: Set<CalendarDay>

        public init(
            goal: TrainingGoal, runs: [RunActivity] = [], checkIns: [CheckIn] = [], sessions: [StrengthSession] = [],
            routines: [Routine] = [], exercises: [Exercise] = [], restDays: Set<CalendarDay> = []
        ) {
            self.goal = goal
            self.runs = runs
            self.checkIns = checkIns
            self.sessions = sessions
            self.routines = routines
            self.exercises = exercises
            self.restDays = restDays
        }
    }

    public struct Proposal: Hashable, Sendable {
        public let assessment: Assessment
        public let originalGoal: TrainingGoal
        public let updatedGoal: TrainingGoal
        public let easedRuns: [PlannedRun]
        public let postponedGoal: TrainingGoal
        public let postponedRuns: [PlannedRun]
        public let postponedStrength: [StrengthChange]

        public var key: String {
            let conflicts = assessment.conflicts.map { conflict -> String in
                switch conflict {
                case let .hardRun(id, day, _), let .lowerBodyStrength(id, day): "\(id):\(day)"
                }
            }.sorted().joined(separator: ",")
            return "post-marathon:\(assessment.finishDay):\(conflicts)"
        }
    }

    public static func propose(_ assessment: Assessment, goal: TrainingGoal) -> Proposal? {
        let runConflictIDs = Set(assessment.conflicts.compactMap { conflict -> UUID? in
            guard case let .hardRun(id, _, _) = conflict else { return nil }
            return id
        })
        let strengthConflictIDs = Set(assessment.conflicts.compactMap { conflict -> UUID? in
            guard case let .lowerBodyStrength(id, _) = conflict else { return nil }
            return id
        })
        let easyReturnAllowed = assessment.options.contains { option in
            if case .familiarEasy = option { return true }
            return false
        }
        let changes = goal.scheduledRuns.compactMap { run -> PlannedRun? in
            guard easyReturnAllowed, let minutes = assessment.familiarEasyMinutes else { return nil }
            guard runConflictIDs.contains(run.id), run.purpose != .race, run.purpose != .rest,
                  run.completion == nil, !run.isPostponed,
                  !assessment.explicitRestDays.contains(run.day),
                  !goal.scheduledRuns.contains(where: { $0.day == run.day && $0.purpose == .rest }) else { return nil }
            return run.easingTo(minutes: minutes)
        }
        let postponements = goal.scheduledRuns.compactMap { run -> PlannedRun? in
            guard runConflictIDs.contains(run.id), run.purpose != .race, run.purpose != .rest,
                  run.completion == nil, !run.isPostponed else { return nil }
            let postponed = run.postponing()
            return postponed.isPostponed ? postponed : nil
        }
        let strengthChanges = goal.scheduledStrength.compactMap { strength -> StrengthChange? in
            guard strengthConflictIDs.contains(strength.id), strength.routineID != nil,
                  !assessment.explicitRestDays.contains(strength.day),
                  !goal.scheduledRuns.contains(where: { $0.day == strength.day && $0.purpose == .rest })
            else { return nil }
            return StrengthChange(id: strength.id, day: strength.day, before: strength,
                                  after: PlannedStrength(id: strength.id, day: strength.day))
        }
        let easier = applying(changes, to: goal)
        let postponed = applying(postponements, strengthChanges: strengthChanges, to: goal)
        return Proposal(assessment: assessment, originalGoal: goal, updatedGoal: easier, easedRuns: changes,
                        postponedGoal: postponed, postponedRuns: postponements,
                        postponedStrength: strengthChanges)
    }

    private static func applying(
        _ changes: [PlannedRun], strengthChanges: [StrengthChange] = [], to goal: TrainingGoal
    ) -> TrainingGoal {
        var updated = goal
        var schedule = goal.scheduledRuns
        for change in changes {
            if let index = schedule.firstIndex(where: { $0.id == change.id }) { schedule[index] = change }
        }
        updated.setRunningSchedule(schedule)
        if !strengthChanges.isEmpty {
            let ids = Set(strengthChanges.map(\.id))
            updated.setStrengthSchedule(goal.scheduledStrength.map { strength in
                ids.contains(strength.id) ? PlannedStrength(id: strength.id, day: strength.day) : strength
            })
        }
        return updated
    }

    /// Only a completed, linked 42 km road event qualifies. Unlinked recordings, ordinary long runs, ultras and
    /// duplicate imports cannot create a trigger.
    public static func assess(
        _ inputs: Inputs, today: CalendarDay, now: Date, calendar: Calendar = .current
    ) -> Assessment? {
        let linked = RunDeduplication.removingDuplicates(inputs.runs)
        let races = inputs.goal.scheduledRuns.compactMap { planned -> (PlannedRun, RunActivity)? in
            guard planned.purpose == .race, planned.isConfirmedRoadMarathon, !planned.isPostponed,
                  let completion = planned.completion,
                  let run = linked.first(where: { completion.matches($0) }),
                  run.distanceMeters.isFinite,
                  (40_000...44_500).contains(Int(run.distanceMeters.rounded())) else { return nil }
            return (planned, run)
        }
        guard let (_, run) = races.max(by: { $0.1.startedAt < $1.1.startedAt }),
              run.startedAt <= now, run.durationSeconds.isFinite, run.durationSeconds > 0 else { return nil }
        let recordedElapsed = run.elapsedSeconds.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let timingKnown = recordedElapsed != nil
        let elapsed = recordedElapsed ?? run.durationSeconds
        let finish = run.startedAt.addingTimeInterval(elapsed)
        guard finish <= now else { return nil }
        let finishDay = CalendarDay(finish, calendar: calendar)
        let dayNumber = calendar.dateComponents(
            [.day], from: finishDay.startDate(in: calendar), to: today.startDate(in: calendar)
        ).day ?? -1
        guard (0...7).contains(dayNumber) else { return nil }

        let usual = usualEasyMinutes(runs: linked, goal: inputs.goal, before: finish, calendar: calendar)
        let easyExample = usual.map { min(20, max(1, $0 / 2)) }
        let options = returnOptions(inputs, context: ReturnContext(
            runs: linked, finishDay: finishDay, finish: finish, dayNumber: dayNumber,
            elapsedHours: timingKnown ? now.timeIntervalSince(finish) / 3_600 : Double(dayNumber * 24),
            familiarEasyMinutes: easyExample, today: today,
            calendar: calendar
        ))
        let conflicts = upcomingConflicts(inputs, finishDay: finishDay, today: today, calendar: calendar)
        return Assessment(finishDay: finishDay, dayNumber: dayNumber,
                          elapsedHours: timingKnown ? now.timeIntervalSince(finish) / 3_600 : Double(dayNumber * 24),
                          familiarEasyMinutes: easyExample,
                          explicitRestDays: inputs.restDays,
                          finishTimingKnown: timingKnown,
                          options: options, conflicts: conflicts, evidence: evidence)
    }

    private static func returnOptions(_ inputs: Inputs, context: ReturnContext) -> [Option] {
        let symptomatic = inputs.checkIns.contains { checkIn in
            guard checkIn.day >= context.finishDay && checkIn.day <= context.today else { return false }
            return checkIn.isSick || checkIn.exerciseWarningSigns == true || checkIn.localizedPain.map {
                $0.zone != nil || $0.limitsMovement == true || !$0.redFlagSet.isEmpty
            } == true
        }
        let racePain = inputs.goal.scheduledRuns.filter(\.isConfirmedRoadMarathon).compactMap(\.completion)
            .contains { completion in
                completion.painDuring == true || completion.painAfter == true
                    || (completion.severityDuring ?? 0) > 0 || (completion.severityAfter ?? 0) > 0
                    || completion.settledByMorning == false
            }
        if symptomatic || racePain { return [.restDay] }
        if inputs.restDays.contains(context.today) || inputs.goal.scheduledRuns.contains(where: {
            $0.day == context.today && $0.purpose == .rest
        }) { return [.restDay] }
        guard context.elapsedHours >= 48,
              movementAndSorenessSettling(inputs.checkIns, since: context.finishDay, today: context.today)
        else { return [.comfortableWalkOrRest] }
        return [.familiarEasy(minutes: context.familiarEasyMinutes), .comfortableWalkOrRest]
    }

    private static func movementAndSorenessSettling(
        _ checkIns: [CheckIn], since day: CalendarDay, today: CalendarDay
    ) -> Bool {
        let recent = checkIns.filter { $0.day >= day }.sorted { $0.day > $1.day }
        guard let latest = recent.first, latest.day == today,
              latest.legResponse == .normal else { return false }
        if latest.soreness == 0 { return true }
        guard let previous = recent.dropFirst().first, let currentSoreness = latest.soreness,
              let previousSoreness = previous.soreness else { return false }
        return currentSoreness < previousSoreness
    }

    private static func upcomingConflicts(
        _ inputs: Inputs, finishDay: CalendarDay, today: CalendarDay, calendar: Calendar
    ) -> [Conflict] {
        let start = max(finishDay, today)
        let end = finishDay.adding(days: 7, calendar: calendar)
        guard start <= end else { return [] }
        let conflicts = inputs.goal.scheduledRuns.compactMap { planned -> Conflict? in
            guard (start...end).contains(planned.day), !planned.isPostponed, planned.completion == nil,
                  !inputs.restDays.contains(planned.day),
                  !inputs.goal.scheduledRuns.contains(where: { $0.day == planned.day && $0.purpose == .rest }),
                  planned.day > finishDay || planned.day == today,
                  [.intervals, .tempo, .threshold, .long].contains(planned.purpose) else { return nil }
            return .hardRun(id: planned.id, day: planned.day, purpose: planned.purpose)
        } + inputs.goal.scheduledStrength.compactMap { strength -> Conflict? in
            guard (start...end).contains(strength.day), strength.routineID != nil,
                  !inputs.restDays.contains(strength.day),
                  !inputs.goal.scheduledRuns.contains(where: { $0.day == strength.day && $0.purpose == .rest }),
                  let routine = strength.routineID,
                  let template = inputs.routines.first(where: { $0.id == routine }),
                  !inputs.sessions.contains(where: {
                      $0.routineID == routine && $0.endedAt != nil
                          && CalendarDay($0.startedAt, calendar: calendar) == strength.day
                  }),
                  template.exerciseIDs.contains(where: { id in
                      inputs.exercises.first(where: { $0.id == id }).map { exercise in
                          (exercise.primaryMuscles.union(exercise.secondaryMuscles)).contains {
                              $0.region == .lower
                          }
                      } == true
                  })
            else { return nil }
            return .lowerBodyStrength(id: strength.id, day: strength.day)
        }
        return conflicts
    }

    private static func usualEasyMinutes(
        runs: [RunActivity], goal: TrainingGoal, before finish: Date, calendar: Calendar
    ) -> Int? {
        let completions = goal.scheduledRuns.filter { $0.purpose == .easy }.compactMap(\.completion)
        let reference = Array(runs.filter { run in
            run.startedAt < finish && run.distanceMeters > 0 && run.durationSeconds > 0
                && completions.contains(where: { $0.matches(run) })
                && CalendarDay(run.startedAt, calendar: calendar) >= CalendarDay(finish, calendar: calendar)
                    .adding(days: -56, calendar: calendar)
        }.sorted { $0.startedAt > $1.startedAt }.prefix(5))
        guard !reference.isEmpty else { return nil }
        return Int(reference.map { $0.durationSeconds / 60 }.sorted()[ (reference.count - 1) / 2 ].rounded())
    }
}
