import Analytics
import Domain
import Foundation

/// Shared, local-only explanation of the exact schedule offered for confirmation.
public struct WeekReplanPreview: Sendable {
    public let leadingReason: String
    public let schedule: [String]
    public let tradeoffs: [String]
    public let protectedSessions: [String]
    public let history: [String]
    public let missed: [String]
    public let effortNotes: [String]
    public let disclaimer: String?

    public init(proposal: WeekReplanner.Proposal, original: TrainingGoal, routines: [Routine], calendar: Calendar) {
        let builder = PreviewBuilder(proposal: proposal, original: original, routines: routines, calendar: calendar)
        leadingReason = WeekReplanText.leadingReason(proposal)
        schedule = builder.schedule()
        tradeoffs = builder.tradeoffs()
        protectedSessions = builder.protectedSessions()
        history = builder.history()
        missed = builder.missed()
        effortNotes = WeekReplanNotes.effortNotes(proposal)
        disclaimer = WeekReplanNotes.disclaimer(proposal)
    }

    public var explanations: [String] { protectedSessions + tradeoffs + history }
    public var lines: [String] { schedule + explanations + effortNotes + missed + [disclaimer].compactMap { $0 } }
}

private struct PreviewBuilder {
    let proposal: WeekReplanner.Proposal
    let original: TrainingGoal
    let routines: [Routine]
    let calendar: Calendar

    var updated: TrainingGoal {
        proposal.requiresEasierChoice ? proposal.easierApplied(to: original) : proposal.applied(to: original)
    }

    func date(_ day: CalendarDay) -> String {
        let dates = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday().month().day()
        return day.startDate(in: calendar).formatted(dates)
    }

    func name(_ id: UUID) -> String? {
        if let run = original.scheduledRuns.first(where: { $0.id == id }) { return run.purpose.displayName }
        if let lift = original.scheduledStrength.first(where: { $0.id == id }) {
            return routines.first { $0.id == lift.routineID }?.name ?? L10n.text("Strength")
        }
        return nil
    }

    func schedule() -> [String] {
        proposal.changes.compactMap { change in
            let id: UUID
            let from: CalendarDay
            let target: CalendarDay
            switch change {
            case let .moveRun(value, old, day), let .moveStrength(value, _, old, day):
                (id, from, target) = (value, old, day)
            case let .easeRun(value, day, _, _), let .postponeRun(value, day):
                (id, from, target) = (value, day, day)
            }
            guard let session = name(id) else { return nil }
            if case .postponeRun = change {
                return L10n.format("{1} is postponed from {2}.", session, date(from))
            }
            if let run = updated.scheduledRuns.first(where: { $0.id == id }),
               let old = original.scheduledRuns.first(where: { $0.id == id }), run.purpose != old.purpose {
                return L10n.format("{1} becomes {2} on {3}.", session, run.purpose.displayName, date(target))
            }
            return L10n.format("{1} moves from {2} to {3}.", session, date(from), date(target))
        }
    }

    func tradeoffs() -> [String] {
        proposal.moveCosts.map { cost in
            var lines: [String] = []
            for displaced in cost.displaced {
                guard let session = name(displaced.id) else { continue }
                if let minutes = displaced.minutes {
                    lines.append(L10n.format("{1} gives up {2} min on {3}.", session, minutes, date(cost.target)))
                } else {
                    lines.append(L10n.format(
                        "{1} gives up its slot on {2}; duration is unknown.", session, date(cost.target)
                    ))
                }
            }
            if let next = cost.nextKeyDay, cost.nextKeyAdjacent || cost.nextKeyImpact != .compatible {
                let ids = updated.scheduledRuns.filter {
                    $0.day == next && WeekReplanner.priority(of: $0, goal: updated) == .key
                }.map { $0.id } + updated.scheduledStrength.filter {
                    $0.day == next && WeekReplanner.priority(of: $0, goal: updated) == .key
                }.map { $0.id }
                let session = ids.compactMap(name).first ?? L10n.text("Key session")
                lines.append(L10n.format("The next key session, {1}, is on {2}.", session, date(next)))
            }
            if cost.previousKeyAdjacent { lines.append(L10n.text("A key session is on the previous day.")) }
            for pairing in proposal.pairings where pairing.runID == cost.id || pairing.strengthID == cost.id {
                let other = pairing.runID == cost.id ? pairing.strengthID : pairing.runID
                if let session = name(other) {
                    lines.append(L10n.format(
                        "{1} shares {2} with {3}. Session order and timing are unknown.",
                        name(cost.id) ?? L10n.text("Session"), date(pairing.day), session
                    ))
                }
            }
            if lines.isEmpty {
                lines.append(L10n.format("No supporting work is displaced on {1}.", date(cost.target)))
            }
            return lines.joined(separator: " ")
        }
    }

    func protectedSessions() -> [String] {
        let changed = Set(proposal.changes.map { change -> UUID in
            switch change {
            case let .moveRun(id, _, _), let .easeRun(id, _, _, _), let .postponeRun(id, _),
                 let .moveStrength(id, _, _, _): id
            }
        })
        let first = proposal.moveCosts.map(\.target).min()
        let last = proposal.moveCosts.map(\.target).max()
        let runs = updated.scheduledRuns.filter {
            !changed.contains($0.id) && !$0.isPostponed && $0.completion == nil
                && WeekReplanner.priority(of: $0, goal: updated) == .key
        }.map { ($0.id, $0.day) }
        let lifts = updated.scheduledStrength.filter {
            !changed.contains($0.id) && WeekReplanner.priority(of: $0, goal: updated) == .key
        }.map { ($0.id, $0.day) }
        return (runs + lifts).filter { item in
            guard let first, let last else { return false }
            return item.1 >= first && item.1 <= last.adding(days: 7, calendar: calendar)
        }.sorted { $0.1 < $1.1 }.compactMap { id, day in
            name(id).map { session in L10n.format("{1} stays on {2}.", session, date(day)) }
        }
    }

    func missed() -> [String] {
        proposal.notMadeUp.compactMap { reason in
            guard case let .notMadeUp(id, _, _) = reason, let session = name(id) else { return nil }
            return L10n.format("{1}: {2}", session, WeekReplanText.text(for: reason))
        }
    }

    func history() -> [String] {
        proposal.pairingContexts.filter { context in
            proposal.moveCosts.contains { $0.id == context.id && $0.target == context.target }
        }.map { context in
            L10n.format(
                "For {1}, {2} matched pairings were recorded. Planned order and timing are unknown.",
                date(context.target), context.pairs
            )
        }
    }
}
