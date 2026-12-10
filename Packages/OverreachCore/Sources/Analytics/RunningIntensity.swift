import Domain
import Foundation

/// Running fitness, the training paces that follow from it and how realistic a time goal is (ADR-0061, ADR-0062).
public enum RunningIntensity {
    public static let fitnessEvidence = EvidenceReference(key: "running-fitness-estimate", level: .limited)
    public static let zoneEvidence = EvidenceReference(key: "running-intensity-zones", level: .heuristic)
    public static let timeTrialEvidence = EvidenceReference(key: "running-time-trial", level: .heuristic)

    public struct Settings: Sendable {
        /// A race older than this no longer describes current fitness.
        public var raceWindowDays = 84
        /// A race at most this old is read as current.
        public var currentRaceDays = 42
        public var riegelExponent = 1.06
        /// Race distances the equivalence formula was checked on (up to a half marathon).
        public var distances = 1_500.0...21_200.0
        /// Easy pace as a multiple of the pace held for an hour, fast end first.
        public var easyFactors = (fast: 1.2, slow: 1.35)
        public var rangeFraction = 0.02
        /// Gains seen in about ten weeks of training: 3% to 5% over the period, per week and per block.
        public var plausibleWeeklyGain = 0.003
        public var ambitiousWeeklyGain = 0.005
        public var plausibleBlockGain = 0.03
        public var ambitiousBlockGain = 0.05
        /// A gap above this is beyond any single block. Below the noise floor the goal is the current fitness.
        public var maximumGap = 0.10
        public var noiseGap = 0.015
        /// Net descent per kilometre above which a race time is not comparable.
        public var maximumNetDescentPerKm = 10.0
        /// Durations of a run the athlete can mark as a 12-minute time trial, in minutes. A warm-up lap or a stop
        /// moves the recorded time a little, so the test is not held to exactly 12.
        public var timeTrialMinutes = 10.0...15.0

        public init() {}
    }

    public enum Confidence: Sendable, Equatable {
        /// A race in the last six weeks.
        case recentRace
        /// A race in the last twelve weeks.
        case olderRace
    }

    public enum Source: Sendable, Equatable { case race, timeTrial, training }

    public struct Estimate: Sendable, Equatable {
        public let distanceMeters: Double
        public let seconds: Double
        public let day: CalendarDay
        public let confidence: Confidence?
        public let source: Source
        public var isTimeTrial: Bool { source == .timeTrial }
        /// One-sided uncertainty in fitted training pace, in seconds per kilometre.
        public let trainingPaceRangeSecondsPerKm: ClosedRange<Double>?

        /// Equivalent time for another distance. Nil outside the distances the formula was checked on.
        public func predictedSeconds(for meters: Double, settings: Settings = .init()) -> Double? {
            RunningIntensity.predictedSeconds(
                for: meters, from: distanceMeters, seconds: seconds, settings: settings
            )
        }
    }

    public enum Zone: Sendable, CaseIterable { case easy, threshold, interval, goal }

    public struct Target: Sendable, Equatable {
        public let zone: Zone
        /// Seconds per kilometre, fast to slow.
        public let paceSecondsPerKm: ClosedRange<Double>
    }

    public enum Realism: Sendable, Equatable {
        case withinCurrent, plausible, ambitious, farBeyond
    }

    /// The fastest equivalent performance among recent races and time trials. A race is an activity marked as one or
    /// linked to a planned race; a time trial is a run the athlete marked as one (ADR-0062). Both count the same.
    public static func estimate(
        runs: [RunActivity], schedule: [PlannedRun], today: CalendarDay, calendar: Calendar,
        settings: Settings = .init()
    ) -> Estimate? {
        let linked = schedule.filter { $0.purpose == .race }.compactMap(\.completion)
        let oldest = today.adding(days: -settings.raceWindowDays, calendar: calendar)
        let current = today.adding(days: -settings.currentRaceDays, calendar: calendar)
        let races = RunDeduplication.removingDuplicates(runs).compactMap { run -> Estimate? in
            let day = CalendarDay(run.startedAt, calendar: calendar)
            guard day >= oldest, day <= today,
                  run.kind == .race || run.isTimeTrial == true || linked.contains(where: { $0.matches(run) }),
                  isComparable(run, settings: settings) else { return nil }
            return Estimate(distanceMeters: run.distanceMeters, seconds: run.elapsedSeconds ?? run.durationSeconds,
                            day: day, confidence: day >= current ? .recentRace : .olderRace,
                            source: run.kind != .race && run.isTimeTrial == true ? .timeTrial : .race,
                            trainingPaceRangeSecondsPerKm: nil)
        }
        // Compared at 5 km so races of different lengths rank together.
        return races.min {
            ($0.predictedSeconds(for: 5_000, settings: settings) ?? .infinity)
                < ($1.predictedSeconds(for: 5_000, settings: settings) ?? .infinity)
        }
    }

    /// Use the fitted speed as a 30-minute performance (ADR-0062).
    public static func trainingEstimate(_ speed: CriticalSpeed.Estimate, day: CalendarDay) -> Estimate {
        Estimate(distanceMeters: speed.equivalentDistanceMeters, seconds: CriticalSpeed.Estimate.equivalentSeconds,
                 day: day, confidence: nil, source: .training,
                 trainingPaceRangeSecondsPerKm: speed.paceRangeSecondsPerKm)
    }

    /// Recent runs the athlete can mark as a time trial: about 12 minutes long and passing the same distance, pace
    /// and descent checks as a race. Newest first.
    public static func timeTrialCandidates(
        runs: [RunActivity], today: CalendarDay, calendar: Calendar, settings: Settings = .init()
    ) -> [RunActivity] {
        let oldest = today.adding(days: -settings.raceWindowDays, calendar: calendar)
        return RunDeduplication.removingDuplicates(runs).filter { run in
            let day = CalendarDay(run.startedAt, calendar: calendar)
            let minutes = (run.elapsedSeconds ?? run.durationSeconds) / 60
            return day >= oldest && day <= today && settings.timeTrialMinutes.contains(minutes)
                && isComparable(run, settings: settings)
        }.sorted { $0.startedAt > $1.startedAt }
    }

    /// Pace ranges derived from the estimate. The goal row is the goal's own pace, not a training prescription.
    public static func targets(
        for estimate: Estimate, goal: RunningGoal?, settings: Settings = .init()
    ) -> [Target] {
        let targets = targets(
            distanceMeters: estimate.distanceMeters, seconds: estimate.seconds, goal: goal, settings: settings
        )
        guard let range = estimate.trainingPaceRangeSecondsPerKm else { return targets }
        let slowFactor = range.upperBound / range.lowerBound
        return targets.map { target in
            guard target.zone != .goal else { return target }
            let pace = target.paceSecondsPerKm
            return Target(zone: target.zone, paceSecondsPerKm: pace.lowerBound...(pace.upperBound * slowFactor))
        }
    }

    static func targets(
        distanceMeters: Double, seconds: Double, goal: RunningGoal?, settings: Settings
    ) -> [Target] {
        // Distance covered in an hour by the same equivalence.
        let hourMeters = distanceMeters * pow(3_600 / seconds, 1 / settings.riegelExponent)
        let hourPace = 3_600 / hourMeters * 1_000
        let around = { (pace: Double) in
            (pace * (1 - settings.rangeFraction))...(pace * (1 + settings.rangeFraction))
        }
        var targets = [
            Target(zone: .easy, paceSecondsPerKm:
                (hourPace * settings.easyFactors.fast)...(hourPace * settings.easyFactors.slow)),
            Target(zone: .threshold, paceSecondsPerKm: around(hourPace)),
        ]
        // Interval pace is the pace of a 3 to 5 minute effort: 3 km to 5 km race pace.
        if let threeK = predictedSeconds(for: 3_000, from: distanceMeters, seconds: seconds, settings: settings),
           let fiveK = predictedSeconds(for: 5_000, from: distanceMeters, seconds: seconds, settings: settings) {
            targets.append(Target(zone: .interval, paceSecondsPerKm: (threeK / 3)...(fiveK / 5)))
        }
        if let pace = goal?.targetPaceSecondsPerKm {
            targets.append(Target(zone: .goal, paceSecondsPerKm: pace...pace))
        }
        return targets
    }

    private static func predictedSeconds(
        for meters: Double, from distanceMeters: Double, seconds: Double, settings: Settings
    ) -> Double? {
        guard settings.distances.contains(meters) else { return nil }
        return seconds * pow(meters / distanceMeters, settings.riegelExponent)
    }

    /// Goal time against the equivalent time today. The bands are product heuristics, never a prediction.
    public static func realism(
        goal: RunningGoal, estimate: Estimate, targetDate: CalendarDay?, today: CalendarDay, calendar: Calendar,
        settings: Settings = .init()
    ) -> Realism? {
        guard let target = goal.targetSeconds, target > 0,
              let predicted = estimate.predictedSeconds(for: Double(goal.distanceMeters), settings: settings)
        else { return nil }
        let gap = (predicted - Double(target)) / predicted
        if gap <= 0 { return .withinCurrent }
        if estimate.source == .training { return nil }
        if gap <= settings.noiseGap { return .plausible }
        if gap > settings.maximumGap { return .farBeyond }
        let weeks = targetDate.map { date in
            Double(calendar.dateComponents(
                [.day], from: today.startDate(in: calendar), to: date.startDate(in: calendar)
            ).day ?? 0) / 7
        }
        guard let weeks else {
            if gap <= settings.plausibleBlockGain { return .plausible }
            return gap <= settings.ambitiousBlockGain ? .ambitious : .farBeyond
        }
        let perWeek = weeks > 0 ? gap / weeks : .infinity
        if perWeek <= settings.plausibleWeeklyGain { return .plausible }
        return perWeek <= settings.ambitiousWeeklyGain ? .ambitious : .farBeyond
    }

    private static func isComparable(_ run: RunActivity, settings: Settings) -> Bool {
        let seconds = run.elapsedSeconds ?? run.durationSeconds
        guard settings.distances.contains(run.distanceMeters), seconds.isFinite, seconds > 0 else { return false }
        // Outside 2:30–12:00 /km a race recording is more likely a GPS or timer fault.
        guard (150...720).contains(seconds / run.distanceMeters * 1_000) else { return false }
        let descent = (run.elevationLossMeters ?? 0) - (run.elevationGainMeters ?? 0)
        return descent / (run.distanceMeters / 1_000) <= settings.maximumNetDescentPerKm
    }
}
