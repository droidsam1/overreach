import Domain
import Foundation

/// Local descriptive comparisons. Each invocation fixes the metric and lag before matching.
public enum PersonalRecoveryResponse {
    public enum Metric: Sendable { case overnightRMSSD, restingPulse }
    public enum Exposure: Sendable { case familiarRun, heavyLegs }

    public struct Key: Hashable, Sendable {
        public let source: String
        public let protocolID: String
        public let trainingPhase: String
        public let cycleContext: String
        public let fitnessBand: String
        public let sleepOpportunity: String

        public init(source: String, protocolID: String, trainingPhase: String, cycleContext: String,
                    fitnessBand: String, sleepOpportunity: String) {
            self.source = source
            self.protocolID = protocolID
            self.trainingPhase = trainingPhase
            self.cycleContext = cycleContext
            self.fitnessBand = fitnessBand
            self.sleepOpportunity = sleepOpportunity
        }

        fileprivate var known: Bool {
            [source, protocolID, trainingPhase, cycleContext, fitnessBand, sleepOpportunity]
                .allSatisfy { !$0.isEmpty }
        }
    }

    /// The caller supplies verified context and completed, deduplicated local events.
    public struct Day: Sendable {
        public let day: CalendarDay
        public let key: Key
        public let exposure: Exposure?
        public let confirmedRest: Bool
        public let confounded: Bool
        public let rmssd: Double?
        public let pulse: Double?

        public init(day: CalendarDay, key: Key, exposure: Exposure? = nil, confirmedRest: Bool = false,
                    confounded: Bool = false, rmssd: Double?, pulse: Double?) {
            self.day = day
            self.key = key
            self.exposure = exposure
            self.confirmedRest = confirmedRest
            self.confounded = confounded
            self.rmssd = rmssd
            self.pulse = pulse
        }
    }

    public struct Summary: Equatable, Sendable {
        public let count: Int
        public let medianDifference: Double
        public let lowerQuartile: Double
        public let upperQuartile: Double
        /// First and last anchor day of the compared events and their rest controls.
        public let dates: ClosedRange<CalendarDay>
        public let directions: PairDirections
    }

    public struct Comparison: Equatable, Sendable {
        public let runs: Summary?
        public let heavyLegs: Summary?
    }

    public struct Replicated: Equatable, Sendable {
        public let discovery: Summary
        public let heldOut: Summary
    }

    public struct Result: Equatable, Sendable {
        public let runs: Replicated?
        public let heavyLegs: Replicated?
    }

    /// Classify strength using the same heavy-leg definition as concurrent planning.
    public static func isHeavy(_ session: StrengthSession, lowerBody: Set<UUID>) -> Bool {
        ConcurrentFatigue.legDemand(of: session, lowerBody: lowerBody) == .heavy
    }

    /// Fix the split, metric and lag before inspecting outcomes. Abstain without
    /// 12 discovery and 6 held-out pairs for each exposure separately.
    public static func compare(
        days: [Day], before cutoff: CalendarDay, split: CalendarDay, lag: Int, metric: Metric,
        calendar: Calendar = .current
    ) -> Result {
        let empty = Result(runs: nil, heavyLegs: nil)
        let start = cutoff.adding(days: -90, calendar: calendar)
        let later = split.adding(days: 3, calendar: calendar)
        guard (1...3).contains(lag), start < split, later < cutoff else { return empty }
        let first = evaluate(days: days, window: start..<split, lag: lag, metric: metric, calendar: calendar)
        let second = evaluate(days: days, window: later..<cutoff, lag: lag, metric: metric, calendar: calendar)
        func replicated(_ discovery: Summary?, _ heldOut: Summary?) -> Replicated? {
            guard let discovery, let heldOut, discovery.count >= 12, heldOut.count >= 6 else { return nil }
            return Replicated(discovery: discovery, heldOut: heldOut)
        }
        return Result(runs: replicated(first.runs, second.runs),
                      heavyLegs: replicated(first.heavyLegs, second.heavyLegs))
    }

    /// Differences are percentage points of baseline change for RMSSD and bpm for pulse.
    static func evaluate(
        days: [Day], window: Range<CalendarDay>, lag: Int, metric: Metric, calendar: Calendar
    ) -> Comparison {
        let empty = Comparison(runs: nil, heavyLegs: nil)
        guard (1...3).contains(lag) else { return empty }
        let (start, cutoff) = (window.lowerBound, window.upperBound)
        let grouped = Dictionary(grouping: days, by: \.day)
        // Duplicate dates are ambiguous and cannot supply observations or rest controls.
        let unique = grouped.compactMapValues { $0.count == 1 ? $0.first : nil }
        let anchors = unique.values.filter { $0.day >= start && $0.day < cutoff }
            .sorted { $0.day < $1.day }
        let context = Context(unique: unique, start: start, cutoff: cutoff, lag: lag,
                              metric: metric, calendar: calendar)
        var used: Set<CalendarDay> = []
        var runs: [Double] = []
        var legs: [Double] = []
        var runDays: [CalendarDay] = []
        var legDays: [CalendarDay] = []

        func reserve(_ anchor: Day) {
            for offset in 0...lag { used.insert(anchor.day.adding(days: offset, calendar: calendar)) }
        }

        for anchor in anchors where anchor.exposure != nil {
            guard let effect = change(anchor, rest: false, context: context, used: used) else { continue }
            let previousUsed = used
            reserve(anchor)
            let controls = anchors.filter { candidate in
                guard candidate.key == anchor.key, let distance = calendar.dateComponents(
                    [.day], from: anchor.day.startDate(in: calendar), to: candidate.day.startDate(in: calendar)
                ).day else { return false }
                return abs(distance) <= 14 && change(candidate, rest: true, context: context, used: used) != nil
            }.sorted { lhs, rhs in
                let origin = anchor.day.startDate(in: calendar)
                let left = abs(lhs.day.startDate(in: calendar).timeIntervalSince(origin))
                let right = abs(rhs.day.startDate(in: calendar).timeIntervalSince(origin))
                return left == right ? lhs.day < rhs.day : left < right
            }
            guard let control = controls.first,
                  let controlChange = change(control, rest: true, context: context, used: used) else {
                used = previousUsed
                continue
            }
            reserve(control)
            switch anchor.exposure {
            case .familiarRun:
                runs.append(effect - controlChange)
                runDays += [anchor.day, control.day]
            case .heavyLegs:
                legs.append(effect - controlChange)
                legDays += [anchor.day, control.day]
            case nil: break
            }
        }
        return Comparison(runs: summarize(runs, days: runDays), heavyLegs: summarize(legs, days: legDays))
    }

    private struct Context {
        let unique: [CalendarDay: Day]
        let start: CalendarDay
        let cutoff: CalendarDay
        let lag: Int
        let metric: Metric
        let calendar: Calendar
    }

    private static func change(_ anchor: Day, rest: Bool, context: Context, used: Set<CalendarDay>) -> Double? {
        let (unique, start, cutoff) = (context.unique, context.start, context.cutoff)
        let (lag, metric, calendar) = (context.lag, context.metric, context.calendar)
        guard isClear(anchor, rest: rest, context: context, used: used) else { return nil }
        // The overnight reading ending on the event day precedes the session.
        let previous = anchor.day
        let end = anchor.day.adding(days: lag, calendar: calendar)
        guard let baseline = unique[previous], let outcome = unique[end] else { return nil }
        switch metric {
        case .overnightRMSSD:
            guard let first = baseline.rmssd, let last = outcome.rmssd,
                  first.isFinite, last.isFinite, first > 0, last > 0 else { return nil }
            let difference = 100 * (last - first) / first
            return difference.isFinite ? difference : nil
        case .restingPulse:
            guard let first = baseline.pulse, let last = outcome.pulse,
                  first.isFinite, last.isFinite, first > 0, last > 0 else { return nil }
            let difference = last - first
            return difference.isFinite ? difference : nil
        }
    }

    private static func isClear(_ anchor: Day, rest: Bool, context: Context, used: Set<CalendarDay>) -> Bool {
        let (unique, start, cutoff) = (context.unique, context.start, context.cutoff)
        let (lag, calendar) = (context.lag, context.calendar)
        guard anchor.key.known, !anchor.confounded,
              rest ? (anchor.confirmedRest && anchor.exposure == nil)
                       : (!anchor.confirmedRest && anchor.exposure != nil)
        else { return false }
        let previous = anchor.day.adding(days: -1, calendar: calendar)
        let end = anchor.day.adding(days: lag, calendar: calendar)
        guard previous >= start, end < cutoff else { return false }
        // Require a confirmed rest day before each event or control anchor.
        for offset in -1 ... -1 {
            let date = anchor.day.adding(days: offset, calendar: calendar)
            guard date >= start, let item = unique[date], item.key == anchor.key,
                  item.confirmedRest, item.exposure == nil, !item.confounded else { return false }
        }
        for offset in 0...lag {
            let date = anchor.day.adding(days: offset, calendar: calendar)
            guard !used.contains(date), let item = unique[date], item.key == anchor.key,
                  !item.confounded else { return false }
            if offset != 0 && (!item.confirmedRest || item.exposure != nil) { return false }
        }
        return true
    }

    private static func summarize(_ values: [Double], days: [CalendarDay]) -> Summary? {
        guard !values.isEmpty, let first = days.min(), let last = days.max() else { return nil }
        let sorted = values.sorted()
        func quantile(_ probability: Double) -> Double {
            let index = Double(sorted.count - 1) * probability
            let low = Int(index.rounded(.down))
            let high = Int(index.rounded(.up))
            return sorted[low] + (sorted[high] - sorted[low]) * (index - Double(low))
        }
        return Summary(count: sorted.count, medianDifference: quantile(0.5),
                       lowerQuartile: quantile(0.25), upperQuartile: quantile(0.75), dates: first...last,
                       directions: PairDirections(values))
    }
}
