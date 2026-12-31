import Domain
import Foundation

extension RunningRecoveryComparison {
    /// Everything that has to be equal for two runs to be compared.
    struct Key: Hashable {
        let protocolName: String
        var context: Context
        let source: DataSourceKind
        let kind: RunActivity.Kind
        /// Segment conditions, grade and duration band for the heart rate anchor.
        let segment: String
    }

    struct Candidate {
        let id: String
        let day: CalendarDay
        let startedAt: Date
        let key: Key
        let duration: Double
        let temperature: Double?
        let anchorValue: Double
        let anchorTolerance: Double
        /// Metres per second.
        let speed: Double
        let readings: [Reading]
        var exposed = false
    }

    private struct Anchored {
        let value: Double
        let tolerance: Double
        let speed: Double
        let segment: String
    }

    struct Screened {
        /// Source and activity id of the screened recording.
        let id: String
        let day: CalendarDay
        let outcome: Swift.Result<Candidate, Exclusion>
    }

    /// Earlier recordings of the same protocol and route needed before a run counts as familiar.
    private static let familiarityFloor = 2

    static func screen(
        _ observations: [Observation], contract: Contract, through cutoff: Date, calendar: Calendar
    ) -> [Screened] {
        // The merged record keeps details only the dropped copy had, such as the time-trial mark.
        let canonical = Dictionary(
            RunDeduplication.removingDuplicates(observations.map(\.run)).map { (identity($0), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var seen: Set<String> = []
        var earlier: [Key: Int] = [:]
        let ordered = observations.sorted {
            ($0.run.startedAt, identity($0.run)) < ($1.run.startedAt, identity($1.run))
        }
        return ordered.map { observation in
            let run = observation.run
            let id = identity(run)
            let day = CalendarDay(run.startedAt, calendar: calendar)
            guard let merged = canonical[id], seen.insert(id).inserted else {
                return Screened(id: id, day: day, outcome: .failure(.duplicate))
            }
            var outcome = candidate(observation, run: merged, anchor: contract.anchor, through: cutoff, day: day)
            if case let .success(value) = outcome {
                // Knowing a route does not depend on the cycle phase; only matching does.
                var familiarity = value.key
                familiarity.context = value.key.context.ignoringCyclePhase
                if earlier[familiarity, default: 0] < familiarityFloor { outcome = .failure(.unfamiliar) }
                earlier[familiarity, default: 0] += 1
            }
            return Screened(id: id, day: day, outcome: outcome)
        }
    }

    /// Splits on the one reading of the run's own day that was available before it started.
    static func contrast(_ candidate: Candidate, contract: Contract) -> Swift.Result<Candidate, Exclusion> {
        let readings = candidate.readings.filter {
            $0.signal == contract.signal && $0.source == contract.source && !$0.source.isEmpty
                && $0.day == candidate.day && $0.availableAt < candidate.startedAt && $0.value.isFinite
        }
        guard readings.count == 1, let reading = readings.first else { return .failure(.reading) }
        let exposed = contract.exposed.contains(reading.value)
        guard exposed != contract.reference.contains(reading.value) else { return .failure(.outsideContrast) }
        var result = candidate
        result.exposed = exposed
        return .success(result)
    }

    static func identity(_ run: RunActivity) -> String { "\(run.source.rawValue):\(run.id)" }

    private static func candidate(
        _ observation: Observation, run: RunActivity, anchor: Anchor, through cutoff: Date, day: CalendarDay
    ) -> Swift.Result<Candidate, Exclusion> {
        if let reason = runExclusion(run, through: cutoff) ?? conditionExclusion(observation) {
            return .failure(reason)
        }
        let report = observation.report
        guard report.activityID == run.id, report.source == run.source, let name = report.easyRunProtocol,
              report.conditionsComparable == true, report.progressionComparable == true, let kind = run.kind
        else { return .failure(.unconfirmed) }
        guard observation.contextEligible, let context = observation.context, !context.route.isEmpty,
              !context.sensorID.isEmpty, !context.phase.isEmpty else { return .failure(.context) }
        let value: Anchored
        switch anchored(observation, anchor: anchor, sensorID: context.sensorID) {
        case let .success(found): value = found
        case let .failure(reason): return .failure(reason)
        }
        return .success(Candidate(
            id: identity(run), day: day, startedAt: run.startedAt,
            key: Key(protocolName: name, context: context, source: run.source, kind: kind, segment: value.segment),
            duration: run.durationSeconds, temperature: observation.temperatureCelsius,
            anchorValue: value.value, anchorTolerance: value.tolerance, speed: value.speed,
            readings: observation.readings
        ))
    }

    private static func anchored(
        _ observation: Observation, anchor: Anchor, sensorID: String
    ) -> Swift.Result<Anchored, Exclusion> {
        let run = observation.run
        switch anchor {
        case .effort:
            guard let rating = observation.report.validRPE else { return .failure(.effort) }
            return .success(Anchored(
                value: rating, tolerance: 0.5, speed: run.distanceMeters / run.durationSeconds, segment: ""
            ))
        case .heartRate:
            guard let segment = observation.segment, identity(segment.run) == identity(run),
                  segment.sensorID == sensorID, ComparableRunningHeartRate.qualifies(segment)
            else { return .failure(.heartRate) }
            let pace = (segment.paceSecondsPerKilometer.lowerBound + segment.paceSecondsPerKilometer.upperBound) / 2
            let grade = Int((segment.gradePercent.lowerBound / 2).rounded(.down))
            return .success(Anchored(
                value: segment.heartRateBPM, tolerance: 5, speed: 1_000 / pace,
                segment: "\(segment.conditionsID)|\(grade)|\(Int(segment.durationSeconds / 60))"
            ))
        }
    }

    private static func runExclusion(_ run: RunActivity, through cutoff: Date) -> Exclusion? {
        guard run.kind == .training || run.kind == .treadmill, run.isTimeTrial != true else { return .unconfirmed }
        guard run.durationSeconds.isFinite, run.durationSeconds >= 600,
              run.distanceMeters.isFinite, run.distanceMeters >= 1_000,
              let elapsed = run.elapsedSeconds, elapsed.isFinite,
              run.startedAt.addingTimeInterval(elapsed) <= cutoff else { return .incomplete }
        // Pauses above 2% of the run, or any recorded walking or standing, count as an interruption.
        guard elapsed <= run.durationSeconds * 1.02, run.runWalk?.walking == nil, run.runWalk?.standing == nil
        else { return .interrupted }
        return nil
    }

    /// Outdoor runs need a temperature. A treadmill run may rely on the athlete's confirmation alone.
    private static func conditionExclusion(_ observation: Observation) -> Exclusion? {
        guard let temperature = observation.temperatureCelsius else {
            return observation.run.kind == .treadmill ? nil : .weather
        }
        guard temperature.isFinite, (-80...60).contains(temperature) else { return .weather }
        let tier = RunHeatContext.tier(
            temperatureCelsius: temperature, humidityPercent: observation.humidityPercent
        )
        return tier == nil ? nil : .hot
    }
}
