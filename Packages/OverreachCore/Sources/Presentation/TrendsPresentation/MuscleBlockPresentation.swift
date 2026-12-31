import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

public struct MuscleBlockReference: Identifiable, Hashable, Sendable {
    public let loadKg: Double
    public let effort: Double
    public let title: String
    public var id: String { "\(loadKg):\(effort)" }
}

public struct MuscleBlockRequest: Sendable {
    public var anchor: UUID
    public var muscle: MuscleGroup
    public var reference: MuscleBlockReference
    public var first: Date
    public var second: Date
    public var confirmsCoverage: Bool
    public var confirmsContext: Bool
    public var firstRunningKm: Double?
    public var secondRunningKm: Double?

    public init(anchor: UUID, muscle: MuscleGroup, reference: MuscleBlockReference, first: Date, second: Date,
                confirmsCoverage: Bool, confirmsContext: Bool, firstRunningKm: Double? = nil,
                secondRunningKm: Double? = nil) {
        self.anchor = anchor
        self.muscle = muscle
        self.reference = reference
        self.first = first
        self.second = second
        self.confirmsCoverage = confirmsCoverage
        self.confirmsContext = confirmsContext
        self.firstRunningKm = firstRunningKm
        self.secondRunningKm = secondRunningKm
    }
}

public struct MuscleBlockRow: Sendable {
    public let period: String
    public let dose: String
    public let performance: String
    public let running: String
}

public enum MuscleBlockReading: Sendable {
    case compared(first: MuscleBlockRow, second: MuscleBlockRow, observation: String)
    case unavailable(MuscleBlockComparison.Unavailable)
}

extension MuscleBlockReading {
    public var unavailableText: String? {
        guard case let .unavailable(reason) = self else { return nil }
        switch reason {
        case .invalidTarget: return L10n.text("The selected muscle or reference lift is not mapped reliably.")
        case .invalidPeriod: return L10n.text("Choose two separate, completed two-week blocks.")
        case .incompleteCoverage: return L10n.text("Confirm that the workout log is complete for both blocks.")
        case .ambiguousMapping:
            return L10n.text("Muscle mapping is missing or ambiguous. A changed mapping prevents comparison.")
        case .changedContext:
            return L10n.text("Confirm the same lift equipment and technique in both blocks.")
        case .insufficientPerformance:
            return L10n.text("Each block needs two sessions at the reference load and effort.")
        }
    }
}

enum MuscleBlockPresentation {
    struct Records {
        let sessions: [StrengthSession]
        let exercises: [Exercise]
        let runs: [RunActivity]
    }

    static func defaultDates(now: Date, calendar: Calendar) -> (first: Date, second: Date) {
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let first = calendar.date(byAdding: .weekOfYear, value: -4, to: start) ?? start
        let second = calendar.date(byAdding: .weekOfYear, value: -2, to: start) ?? start
        return (first, second)
    }

    static func references(_ sets: [StrengthPerformance.RecordedSet], format: Format) -> [MuscleBlockReference] {
        let candidates = sets.filter {
            $0.source == .app && $0.kind != .dropSet
                && $0.rpe.map { $0.isFinite && (1...10).contains($0) } == true
        }
        let pairs = Set(candidates.compactMap { set -> ReferencePair? in
            guard let effort = set.rpe else { return nil }
            return ReferencePair(load: set.weightKg, effort: effort)
        })
        return pairs.sorted { ($0.load, $0.effort) < ($1.load, $1.effort) }.map {
            MuscleBlockReference(loadKg: $0.load, effort: $0.effort,
                                 title: L10n.format("{1} · RPE {2}", format.weight($0.load), format.number($0.effort)))
        }
    }

    private struct ReferencePair: Hashable {
        let load: Double
        let effort: Double
    }

    static func read(_ request: MuscleBlockRequest, records: Records,
                     now: Date, calendar: Calendar, format: Format) -> MuscleBlockReading {
        guard request.confirmsCoverage else { return .unavailable(.incompleteCoverage) }
        guard request.confirmsContext else { return .unavailable(.changedContext) }
        func block(_ date: Date, running: Double?) -> MuscleBlockComparison.Block? {
            guard let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start,
                  let next = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let end = calendar.date(byAdding: .weekOfYear, value: 2, to: start)
            let recorded = records.runs.filter { run in
                guard let end else { return false }
                return run.startedAt >= start && run.startedAt < end
            }
            let distances = recorded.map(\.distanceMeters)
            let recordedKm = distances.isEmpty || !distances.allSatisfy { $0.isFinite && $0 > 0 }
                ? nil : distances.reduce(0, +) / 1000
            let validRunning = running.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } ?? recordedKm
            return .init(start: start, weeks: 2, coveredWeeks: [start, next], context: "confirmed",
                         runningKilometres: validRunning)
        }
        guard withinHistory(request, now: now, calendar: calendar) else { return .unavailable(.incompleteCoverage) }
        guard let first = block(request.first, running: request.firstRunningKm),
              let second = block(request.second, running: request.secondRunningKm),
              request.reference.effort.isFinite else { return .unavailable(.invalidPeriod) }
        // Match the selected recorded effort exactly. The user chooses this reference before comparison.
        let match = MuscleBlockComparison.Match(
            loadKg: request.reference.loadKg, effort: request.reference.effort...request.reference.effort
        )
        let indexed = Dictionary(records.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let outcome = MuscleBlockComparison.evaluate(first, second, query: .init(
            muscle: request.muscle, anchor: request.anchor, match: match, sessions: records.sessions,
            exercises: indexed, now: now, calendar: calendar
        ))
        switch outcome {
        case let .unavailable(reason): return .unavailable(reason)
        case let .compared(left, right):
            let direct = left.directWorkingSets / Double(left.weeks)
            let otherDirect = right.directWorkingSets / Double(right.weeks)
            let partial = left.weeklyFractionalSets - direct
            let otherPartial = right.weeklyFractionalSets - otherDirect
            let observation = L10n.format(
                "Weekly set credit {1} → {2} · Median reps {3} → {4}",
                format.number(left.weeklyFractionalSets), format.number(right.weeklyFractionalSets),
                format.number(left.medianReps ?? 0), format.number(right.medianReps ?? 0)
            )
            return .compared(
                first: row(left, direct: direct, partial: partial, format: format),
                second: row(right, direct: otherDirect, partial: otherPartial, format: format),
                observation: observation
            )
        }
    }

    private static func withinHistory(_ request: MuscleBlockRequest, now: Date, calendar: Calendar) -> Bool {
        let today = calendar.startOfDay(for: now)
        guard let earliest = calendar.date(byAdding: .day, value: -TrainingRecordLoader.historyDays, to: today),
              let first = calendar.dateInterval(of: .weekOfYear, for: request.first)?.start,
              let second = calendar.dateInterval(of: .weekOfYear, for: request.second)?.start else { return false }
        return first >= earliest && second >= earliest
    }

    private static func row(_ summary: MuscleBlockComparison.Summary, direct: Double, partial: Double,
                            format: Format) -> MuscleBlockRow {
        let dose = L10n.format("Weekly direct sets {1} · Secondary credit {2}",
                               format.number(direct), format.number(partial))
        let performance = L10n.format("Median reps {1} · Matched sessions {2}",
                                      format.number(summary.medianReps ?? 0),
                                      format.number(Double(summary.sampleCount)))
        let running = summary.runningKilometres.map {
            L10n.format("Running distance {1} km", format.number($0))
        } ?? L10n.text("Running distance not supplied")
        return MuscleBlockRow(period: summary.start.formatted(date: .abbreviated, time: .omitted),
                              dose: dose, performance: performance, running: running)
    }
}
