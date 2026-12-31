import Domain
import Foundation

extension RunLiftPairingComparison {
    struct LiftCandidate {
        let goal: String
        let context: LiftingReadinessComparison.Context
        let source: DataSourceKind
        let first: LiftingReadinessComparison.FirstSet
        /// The whole prescription of the measured exercise.
        let prescribed: [RecordedExerciseTarget.Set]
        /// A set after the first was skipped or done with less load or fewer reps than prescribed.
        let fellShort: Bool
    }

    enum Measure {
        case lift(LiftCandidate)
        case run(goal: String, RunningRecoveryComparison.Candidate)
    }

    struct Item {
        let id: String
        let startedAt: Date
        let outcome: Outcome
        let measure: Measure
    }

    private struct Rejection: Error {
        let reason: Exclusion
        init(_ reason: Exclusion) { self.reason = reason }
    }

    /// Splits observations into pairings and sessions done alone. Symptoms are recorded before eligibility is
    /// checked, so an excluded session with symptoms still shows in its group.
    struct Screening {
        let history: History
        let cutoff: Date
        let calendar: Calendar
        private var seen: Set<String> = []
        private var paired: [Group: [Item]] = [:]
        private var alone: [Item] = []
        private var symptomatic: [Group: [SymptomReport]] = [:]
        private var excluded: [Group: [Exclusion: Int]] = [:]
        private var unplacedSymptomatic: [SymptomReport] = []
        private var otherSymptomatic: [SymptomReport] = []
        private var missing: [MissingInterval] = []
        private var exclusions: [Exclusion: Int] = [:]

        init(history: History, cutoff: Date, calendar: Calendar) {
            self.history = history
            self.cutoff = cutoff
            self.calendar = calendar
        }

        private var lookbackStart: Date {
            calendar.date(byAdding: .day, value: -89, to: calendar.startOfDay(for: cutoff)) ?? cutoff
        }

        mutating func screen(_ lifts: [Lift]) {
            let ordered = lifts.filter { $0.session.startedAt >= lookbackStart && $0.session.startedAt <= cutoff }
                .sorted {
                    ($0.session.startedAt, $0.session.id.uuidString, $0.entryID.uuidString)
                        < ($1.session.startedAt, $1.session.id.uuidString, $1.entryID.uuidString)
                }
            for lift in ordered {
                let session = lift.session
                guard seen.insert("\(session.id):\(lift.entryID)").inserted else {
                    reject(.lift(.duplicate))
                    continue
                }
                guard let entry = session.entries.first(where: { $0.id == lift.entryID }) else {
                    reject(.lift(.target))
                    continue
                }
                let target = Target(id: session.id.uuidString, startedAt: session.startedAt,
                                    outcome: .lift(exercise: entry.exerciseID))
                let placed = place(lift, target, history: history, calendar: calendar)
                record(target, placed, measure: measure(lift))
            }
        }

        mutating func screen(_ runs: [Run]) {
            let recent = runs.filter {
                $0.observation.run.startedAt >= lookbackStart && $0.observation.run.startedAt <= cutoff
            }
            // Only the protocol, effort and conditions checks of the recovery comparison apply here.
            let contract = RunningRecoveryComparison.Contract(
                anchor: .effort, signal: .energy, source: "", exposed: 0...0, reference: 0...0
            )
            let screened = RunningRecoveryComparison.screen(
                recent.map(\.observation), contract: contract, through: cutoff, calendar: calendar
            )
            let byID = Dictionary(recent.map { (RunningRecoveryComparison.identity($0.observation.run), $0) },
                                  uniquingKeysWith: { first, _ in first })
            for result in screened {
                if case .failure(.duplicate) = result.outcome {
                    reject(.run(.duplicate))
                    continue
                }
                guard let run = byID[result.id], seen.insert(result.id).inserted else {
                    reject(.run(.duplicate))
                    continue
                }
                let activity = run.observation.run
                let target = Target(
                    id: result.id, startedAt: activity.startedAt,
                    outcome: .run(protocolName: run.observation.report.easyRunProtocol)
                )
                let placed = place(activity, target, history: history, calendar: calendar)
                record(target, placed, measure: measure(run, result.outcome))
            }
        }

        private func measure(
            _ run: Run,
            _ screened: Swift.Result<RunningRecoveryComparison.Candidate, RunningRecoveryComparison.Exclusion>
        ) -> Swift.Result<Measure, Rejection> {
            switch screened {
            case let .failure(reason):
                return .failure(Rejection(.run(reason)))
            case let .success(candidate):
                guard let goal = run.goal, !goal.isEmpty else { return .failure(Rejection(.goal)) }
                return .success(.run(goal: goal, candidate))
            }
        }

        private func measure(_ lift: Lift) -> Swift.Result<Measure, Rejection> {
            let session = lift.session
            guard session.isCompleted(through: cutoff) else { return .failure(Rejection(.lift(.incomplete))) }
            guard lift.contextEligible, let context = lift.context, context.valid else {
                return .failure(Rejection(.lift(.context)))
            }
            guard let goal = lift.goal, !goal.isEmpty else { return .failure(Rejection(.goal)) }
            switch LiftingReadinessComparison.firstSet(of: session, entryID: lift.entryID) {
            case let .success(first):
                let entry = session.entries.first { $0.id == lift.entryID }
                let prescribed = entry?.targetForReview.map(RunLiftPairingComparison.prescription) ?? []
                return .success(.lift(LiftCandidate(
                    goal: goal, context: context, source: session.source, first: first, prescribed: prescribed,
                    fellShort: RunLiftPairingComparison.fellShort(entry?.sets ?? [], of: prescribed)
                )))
            case let .failure(reason):
                return .failure(Rejection(.lift(reason)))
            }
        }

        private mutating func record(
            _ target: Target, _ placed: Placed, measure: Swift.Result<Measure, Rejection>
        ) {
            let placement = placed.placement
            if case let .excluded(reason) = placement { reject(reason) }
            let found = symptoms(
                target, placed: placed, history: history, cutoff: cutoff, calendar: calendar
            )
            let report = SymptomReport(sessionID: target.id, outcome: target.outcome, symptoms: found)
            switch placement {
            case .excluded:
                if !found.isEmpty {
                    otherSymptomatic.append(report)
                    unplacedSymptomatic.append(report)
                }
            case let .missingInterval(kind):
                missing.append(MissingInterval(sessionID: target.id, kind: kind, symptoms: found))
            case let .paired(group):
                recordPaired(group, target, report: report, measure: measure)
            case .alone:
                if !found.isEmpty {
                    otherSymptomatic.append(report)
                } else if let item = item(target, measure) {
                    alone.append(item)
                }
            }
        }

        private mutating func recordPaired(
            _ group: Group, _ target: Target, report: SymptomReport, measure: Swift.Result<Measure, Rejection>
        ) {
            if !report.symptoms.isEmpty {
                symptomatic[group, default: []].append(report)
            } else if let item = item(target, measure) {
                paired[group, default: []].append(item)
            } else if case let .failure(rejection) = measure {
                excluded[group, default: [:]][rejection.reason, default: 0] += 1
            }
        }

        private mutating func item(_ target: Target, _ measure: Swift.Result<Measure, Rejection>) -> Item? {
            switch measure {
            case let .success(value):
                return Item(id: target.id, startedAt: target.startedAt, outcome: target.outcome, measure: value)
            case let .failure(rejection):
                reject(rejection.reason)
                return nil
            }
        }

        private mutating func reject(_ reason: Exclusion) { exclusions[reason, default: 0] += 1 }

        func result() -> Result {
            let matched = RunLiftPairingComparison.match(paired: paired, alone: alone)
            var counts = exclusions
            let unmatched = matched.unmatchedAlone + matched.groups.values.reduce(0) { $0 + $1.unmatched }
            if unmatched > 0 { counts[.unmatched] = unmatched }
            let keys = Set(paired.keys).union(symptomatic.keys).union(excluded.keys)
            let tallies = Dictionary(uniqueKeysWithValues: keys.map { group in
                (group, Tally(
                    matched: matched.groups[group] ?? Matched(), symptomatic: symptomatic[group] ?? [],
                    excluded: excluded[group] ?? [:],
                    shortOfPrescription: RunLiftPairingComparison.shortCount(paired[group] ?? [])
                ))
            })
            let groups = tallies.map { group, tally in
                let contradicted = RunLiftPairingComparison.isContradicted(
                    group, tallies: tallies, missing: missing, unplaced: unplacedSymptomatic
                )
                return RunLiftPairingComparison.summary(group, tally, isContradicted: contradicted)
            }.sorted { String(describing: $0.group) < String(describing: $1.group) }
            return Result(groups: groups, missingIntervals: missing, otherSymptomatic: otherSymptomatic,
                          exclusions: counts)
        }
    }
}
