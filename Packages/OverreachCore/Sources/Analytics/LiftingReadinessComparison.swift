import Domain
import Foundation

/// Local, descriptive comparisons. Callers must establish context and prescribe the contrast before selection.
public enum LiftingReadinessComparison {
    public enum Signal: Hashable, Sendable {
        case sleepHours, restingPulse, hrv(HRVSeriesID), energy, soreness
    }

    /// The timestamp is when this value was available, including for daily summaries.
    public struct Reading: Sendable {
        public let signal: Signal
        public let value: Double
        public let availableAt: Date
        public let source: String

        public init(signal: Signal, value: Double, availableAt: Date, source: String) {
            self.signal = signal
            self.value = value
            self.availableAt = availableAt
            self.source = source
        }
    }

    /// Confirmed comparable conditions. Unknown conditions must be supplied as nil on the observation.
    public struct Context: Hashable, Sendable {
        public let equipment: String
        public let technique: String
        public let phase: String

        public init(equipment: String, technique: String, phase: String) {
            self.equipment = equipment
            self.technique = technique
            self.phase = phase
        }

        var valid: Bool { !equipment.isEmpty && !technique.isEmpty && !phase.isEmpty }
    }

    public struct Observation: Sendable {
        public let session: StrengthSession
        public let entryID: UUID
        public let context: Context?
        /// False when illness, pain, travel, unusual stress, competing sessions or cycle context prevent a match.
        public let contextEligible: Bool
        public let readings: [Reading]

        public init(
            session: StrengthSession, entryID: UUID, context: Context?, contextEligible: Bool, readings: [Reading]
        ) {
            self.session = session
            self.entryID = entryID
            self.context = context
            self.contextEligible = contextEligible
            self.readings = readings
        }
    }

    /// One prespecified signal, source and contrast. Values outside both bands are excluded.
    public struct Contract: Sendable {
        public let signal: Signal
        public let source: String
        public let exposed: ClosedRange<Double>
        public let reference: ClosedRange<Double>

        public init(signal: Signal, source: String, exposed: ClosedRange<Double>, reference: ClosedRange<Double>) {
            self.signal = signal
            self.source = source
            self.exposed = exposed
            self.reference = reference
        }
    }

    public enum Exclusion: String, Error, Hashable, Sendable {
        case duplicate, incomplete, context, reduced, equipment, target, reading, outsideContrast, unmatched
    }

    public struct Spread: Equatable, Sendable {
        public let count: Int
        public var isEmpty: Bool { median == nil }
        public let median: Double?
        public let range: ClosedRange<Double>?
    }

    public struct Result: Sendable {
        public let eligibleExposed: Int
        public let eligibleReference: Int
        public let pairs: Int
        /// First and last start time of the matched sessions; nil without a pair.
        public let dates: ClosedRange<Date>?
        public let repDirections: PairDirections
        /// Exposed minus reference, in completed reps and reported RPE respectively.
        public let repDifferences: Spread
        public let effortDifferences: Spread
        public let exclusions: [Exclusion: Int]
    }

    public struct Evaluation: Sendable {
        public let discovery: Result
        public let heldOut: Result

        /// Floors are product heuristics. Coverage alone never establishes an effect.
        public var hasMinimumRepPairs: Bool {
            discovery.repDifferences.count >= 12 && heldOut.repDifferences.count >= 6
        }
        public var hasMinimumEffortPairs: Bool {
            discovery.effortDifferences.count >= 12 && heldOut.effortDifferences.count >= 6
        }
    }

    private struct Candidate {
        let session: StrengthSession
        let exercise: UUID
        let context: Context
        let target: RecordedExerciseTarget.Set
        let reps: Int
        let rpe: Double?
        let exposed: Bool
        let readingTime: Date
    }

    private struct Pair {
        let left: Candidate
        let right: Candidate
        let distance: TimeInterval
    }

    /// First working set only. Match without replacement within 14 days, without using outcomes to rank.
    /// This descriptive result never changes readiness, progression or prescribed loads.
    public static func evaluate(
        _ observations: [Observation], contract: Contract, through cutoff: Date,
        split: Date, calendar: Calendar
    ) -> Evaluation {
        let start = calendar.date(byAdding: .day, value: -89, to: calendar.startOfDay(for: cutoff)) ?? cutoff
        let heldOutStart = calendar.date(byAdding: .day, value: 1, to: split) ?? cutoff
        let discovery = observations.filter { $0.session.startedAt >= start && $0.session.startedAt < split }
        let heldOut = observations.filter { $0.session.startedAt >= max(start, heldOutStart) }
        return Evaluation(
            discovery: compare(discovery, contract: contract, through: min(split, cutoff)),
            heldOut: compare(heldOut, contract: contract, through: cutoff, readingFloor: split,
                             excludedIDs: Set(discovery.map { $0.session.id }))
        )
    }

    private static func compare(
        _ observations: [Observation], contract: Contract, through cutoff: Date, readingFloor: Date? = nil,
        excludedIDs: Set<UUID> = []
    ) -> Result {
        var excluded: [Exclusion: Int] = [:]
        func reject(_ reason: Exclusion) { excluded[reason, default: 0] += 1 }
        var seen = excludedIDs
        var candidates: [Candidate] = []
        let ordered = observations.sorted {
            ($0.session.startedAt, $0.session.id.uuidString, $0.entryID.uuidString)
                < ($1.session.startedAt, $1.session.id.uuidString, $1.entryID.uuidString)
        }
        for observation in ordered {
            let session = observation.session
            guard seen.insert(session.id).inserted else { reject(.duplicate); continue }
            switch candidate(for: observation, contract: contract, through: cutoff, readingFloor: readingFloor) {
            case let .success(value): candidates.append(value)
            case let .failure(reason): reject(reason)
            }
        }
        let exposed = candidates.filter(\.exposed)
        let reference = candidates.filter { !$0.exposed }
        let possible = exposed.flatMap { left in
            reference.compactMap { right -> Pair? in
                let distance = abs(right.session.startedAt.timeIntervalSince(left.session.startedAt))
                guard distance <= 14 * 86400, comparable(left, right) else { return nil }
                return Pair(left: left, right: right, distance: distance)
            }
        }.sorted {
            ($0.distance, $0.left.session.id.uuidString, $0.right.session.id.uuidString)
                < ($1.distance, $1.left.session.id.uuidString, $1.right.session.id.uuidString)
        }
        var used = Set<UUID>()
        var usedReadings = Set<Date>()
        var reps: [Double] = []
        var effort: [Double] = []
        for pair in possible {
            guard !used.contains(pair.left.session.id), !used.contains(pair.right.session.id),
                  pair.left.readingTime != pair.right.readingTime,
                  !usedReadings.contains(pair.left.readingTime), !usedReadings.contains(pair.right.readingTime)
            else { continue }
            usedReadings.insert(pair.left.readingTime)
            usedReadings.insert(pair.right.readingTime)
            used.insert(pair.left.session.id)
            used.insert(pair.right.session.id)
            reps.append(Double(pair.left.reps - pair.right.reps))
            if let leftEffort = pair.left.rpe, let rightEffort = pair.right.rpe {
                effort.append(leftEffort - rightEffort)
            }
        }
        for candidate in candidates where !used.contains(candidate.session.id) { reject(.unmatched) }
        let times = candidates.filter { used.contains($0.session.id) }.map(\.session.startedAt)
        let dates = times.min().flatMap { first in times.max().map { first...$0 } }
        return result(candidates, dates: dates, reps: reps, effort: effort, exclusions: excluded)
    }

    private static func result(
        _ candidates: [Candidate], dates: ClosedRange<Date>?, reps: [Double], effort: [Double],
        exclusions: [Exclusion: Int]
    ) -> Result {
        let exposed = candidates.count { $0.exposed }
        return Result(eligibleExposed: exposed, eligibleReference: candidates.count - exposed, pairs: reps.count,
               dates: dates, repDirections: PairDirections(reps), repDifferences: spread(reps),
               effortDifferences: spread(effort), exclusions: exclusions)
    }

    private static func candidate(
        for observation: Observation, contract: Contract, through cutoff: Date, readingFloor: Date?
    ) -> Swift.Result<Candidate, Exclusion> {
        let session = observation.session
        guard session.isCompleted(through: cutoff), let end = session.endedAt, end >= session.startedAt
        else { return .failure(.incomplete) }
        guard observation.contextEligible, let context = observation.context, context.valid else {
            return .failure(.context)
        }
        let first: FirstSet
        switch firstSet(of: session, entryID: observation.entryID) {
        case let .success(value): first = value
        case let .failure(reason): return .failure(reason)
        }
        let contrast = readingContrast(observation, contract: contract, floor: readingFloor)
        switch contrast {
        case let .failure(reason): return .failure(reason)
        case let .success((exposed, readingTime)):
            return .success(Candidate(session: session, exercise: first.exercise, context: context,
                                      target: first.target, reps: first.reps, rpe: first.rpe, exposed: exposed,
                                      readingTime: readingTime))
        }
    }

    /// The first working set of one exercise, performed as prescribed.
    struct FirstSet {
        let exercise: UUID
        let target: RecordedExerciseTarget.Set
        let reps: Int
        let rpe: Double?
    }

    /// Reads the outcome shared by the local lifting comparisons. The caller checks completion.
    static func firstSet(of session: StrengthSession, entryID: UUID) -> Swift.Result<FirstSet, Exclusion> {
        guard let entry = session.entries.first(where: { $0.id == entryID }),
              entry.countsForProgression, let target = entry.targetForReview else { return .failure(.target) }
        guard !target.differentEquipment else { return .failure(.equipment) }
        guard target.isReducedDay != true, session.rotationCap == nil else { return .failure(.reduced) }
        guard target.unavailableSetIndices.isEmpty, let prescribed = target.sets.first,
              target.startingSets.map({ $0.first == prescribed }) ?? true,
              let load = prescribed.weightKg, load.isFinite, load > 0, prescribed.reps > 0,
              (1...10).contains(prescribed.targetRPE),
              let set = firstWorkingSet(entry: entry, target: target), let reps = set.reps, reps > 0,
              let actual = set.weightKg, actual.isFinite, StrengthPerformance.sameLoad(actual, load)
        else { return .failure(.target) }
        let rpe = set.rpe.flatMap { $0.isFinite && (1...10).contains($0) ? $0 : nil }
        return .success(FirstSet(exercise: entry.exerciseID, target: prescribed, reps: reps, rpe: rpe))
    }

    private static func readingContrast(
        _ observation: Observation, contract: Contract, floor: Date?
    ) -> Swift.Result<(Bool, Date), Exclusion> {
        let start = observation.session.startedAt
        let readings = observation.readings.filter { reading in
            reading.signal == contract.signal && reading.source == contract.source && !reading.source.isEmpty
                && reading.availableAt < start && start.timeIntervalSince(reading.availableAt) <= 86400
                && reading.value.isFinite && (floor.map { reading.availableAt >= $0 } ?? true)
        }
        guard readings.count == 1, let reading = readings.first else { return .failure(.reading) }
        let exposed = contract.exposed.contains(reading.value)
        let reference = contract.reference.contains(reading.value)
        guard exposed != reference else { return .failure(.outsideContrast) }
        return .success((exposed, reading.availableAt))
    }

    private static func firstWorkingSet(entry: ExerciseEntry, target: RecordedExerciseTarget) -> WorkoutSet? {
        guard let set = entry.sets.first(where: { $0.isWorking }), set.kind == .working else { return nil }
        if let links = target.performedSetIDs, links[0] != set.id { return nil }
        return set
    }

    private static func comparable(_ lhs: Candidate, _ rhs: Candidate) -> Bool {
        guard lhs.exercise == rhs.exercise, lhs.context == rhs.context, lhs.session.source == rhs.session.source,
              let leftLoad = lhs.target.weightKg, let rightLoad = rhs.target.weightKg else { return false }
        return StrengthPerformance.sameLoad(leftLoad, rightLoad) && lhs.target.reps == rhs.target.reps
            && lhs.target.targetRPE == rhs.target.targetRPE
    }

    private static func spread(_ values: [Double]) -> Spread {
        let sorted = values.sorted()
        let range = sorted.first.flatMap { low in sorted.last.map { low...$0 } }
        return Spread(count: values.count, median: PerformanceComparison.median(values), range: range)
    }
}
