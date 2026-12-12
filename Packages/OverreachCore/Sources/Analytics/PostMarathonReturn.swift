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
        case heavyLegs(id: UUID, day: CalendarDay)
    }

    public struct Assessment: Hashable, Sendable {
        public let finishDay: CalendarDay
        public let dayNumber: Int
        public let elapsedHours: Double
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

    /// Only a completed, linked 42 km road event qualifies. Unlinked recordings, ordinary long runs, ultras and
    /// duplicate imports cannot create a trigger.
    public static func assess(
        _ inputs: Inputs, today: CalendarDay, now: Date, calendar: Calendar = .current
    ) -> Assessment? {
        let linked = RunDeduplication.removingDuplicates(inputs.runs)
        let races = inputs.goal.scheduledRuns.compactMap { planned -> (PlannedRun, RunActivity)? in
            guard planned.purpose == .race, !planned.isPostponed, let completion = planned.completion,
                  let run = linked.first(where: { completion.matches($0) }),
                  run.kind == .race, run.distanceMeters.isFinite,
                  (40_000...44_500).contains(Int(run.distanceMeters.rounded())) else { return nil }
            return (planned, run)
        }
        guard let (_, run) = races.max(by: { $0.1.startedAt < $1.1.startedAt }),
              run.startedAt <= now, run.durationSeconds.isFinite, run.durationSeconds > 0,
              run.startedAt.addingTimeInterval(run.durationSeconds) <= now else { return nil }
        let finish = run.startedAt.addingTimeInterval(run.durationSeconds)
        let finishDay = CalendarDay(finish, calendar: calendar)
        let dayNumber = calendar.dateComponents(
            [.day], from: finishDay.startDate(in: calendar), to: today.startDate(in: calendar)
        ).day ?? -1
        guard (0...7).contains(dayNumber) else { return nil }

        let options = returnOptions(inputs, context: ReturnContext(
            runs: linked, finishDay: finishDay, finish: finish, dayNumber: dayNumber,
            elapsedHours: now.timeIntervalSince(finish) / 3_600, today: today,
            calendar: calendar
        ))
        let conflicts = upcomingConflicts(inputs, finishDay: finishDay, calendar: calendar)
        return Assessment(finishDay: finishDay, dayNumber: dayNumber,
                          elapsedHours: now.timeIntervalSince(finish) / 3_600, finishTimingKnown: true,
                          options: options, conflicts: conflicts, evidence: evidence)
    }

    private static func returnOptions(_ inputs: Inputs, context: ReturnContext) -> [Option] {
        let symptomatic = inputs.checkIns.contains { checkIn in
            guard checkIn.day >= context.finishDay && checkIn.day <= context.today else { return false }
            return checkIn.isSick || checkIn.exerciseWarningSigns == true || checkIn.localizedPain.map {
                $0.limitsMovement == true || !$0.redFlagSet.isEmpty
            } == true
        }
        if symptomatic { return [.comfortableWalkOrRest] }
        if inputs.restDays.contains(context.today) || inputs.goal.scheduledRuns.contains(where: {
            $0.day == context.today && $0.purpose == .rest
        }) { return [.restDay] }
        guard context.elapsedHours >= 48 else { return [.comfortableWalkOrRest] }
        let usual = usualEasyMinutes(runs: context.runs, goal: inputs.goal, before: context.finish,
                                     calendar: context.calendar)
        return [.familiarEasy(minutes: usual.map { min(20, max(1, $0 / 2)) }), .comfortableWalkOrRest]
    }

    private static func upcomingConflicts(
        _ inputs: Inputs, finishDay: CalendarDay, calendar: Calendar
    ) -> [Conflict] {
        let start = finishDay.adding(days: 1, calendar: calendar)
        let end = finishDay.adding(days: 7, calendar: calendar)
        let conflicts = inputs.goal.scheduledRuns.compactMap { planned -> Conflict? in
            guard (start...end).contains(planned.day), !planned.isPostponed,
                  [.intervals, .tempo, .threshold, .long].contains(planned.purpose) else { return nil }
            return .hardRun(id: planned.id, day: planned.day, purpose: planned.purpose)
        } + inputs.goal.scheduledStrength.compactMap { strength -> Conflict? in
            guard (start...end).contains(strength.day), strength.routineID != nil,
                  let routine = strength.routineID,
                  let template = inputs.routines.first(where: { $0.id == routine }),
                  template.exerciseIDs.contains(where: { id in
                      inputs.exercises.first(where: { $0.id == id })?.primaryMuscles.contains(where: {
                          $0.region == .lower
                      }) == true
                  })
            else { return nil }
            return .heavyLegs(id: strength.id, day: strength.day)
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
