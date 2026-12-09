import Domain
import Foundation

/// The fastest efforts the athlete ran in training: the best time over fixed distances and the longest distance
/// covered in fixed durations (ADR-0062, slice 1). Pace is always distance over the time of a whole window, never an
/// instantaneous speed. A training effort is a lower bound on fitness, never a limit (`running-training-best-efforts`).
public enum RunningBestEfforts {
    public static let evidence = EvidenceReference(key: "running-training-best-efforts", level: .heuristic)

    public struct Settings: Sendable {
        /// Only runs in the last six weeks describe current training.
        public var windowDays = 42
        public var distancesMeters: [Double] = [400, 800, 1_000, 1_500, 2_000, 3_000, 5_000, 10_000]
        public var durationsSeconds: [Double] = [3, 5, 8, 12, 20, 30].map { $0 * 60 }
        /// Same descent limit as a race in `RunningIntensity`.
        public var maximumNetDescentPerKm = 10.0
        /// Same plausible pace as a race in `RunningIntensity` (2:30–12:00 /km).
        public var plausiblePaceSecondsPerKm = 150.0...720.0
        /// A longer gap between samples is a pause: the recorder stopped or lost the signal.
        public var maximumSampleGapSeconds = 10.0
        /// Standing still this long, with the timer running, is a pause.
        public var stopSeconds = 5.0
        public var stopSpeedMetersPerSecond = 0.5
        /// Faster than this between two samples is a GPS jump, not running.
        public var maximumSpeedMetersPerSecond = 10.0
        /// Tolerance when contiguous laps add up to a target distance.
        public var lapDistanceToleranceMeters = 1.0

        public init() {}
    }

    /// What a best effort is measured over.
    public enum Span: Hashable, Sendable {
        /// Fastest time over this distance.
        case meters(Double)
        /// Longest distance in this time.
        case seconds(Double)
    }

    public enum Basis: Sendable, Equatable {
        /// The recorded samples of the run.
        case track
        /// Whole laps, for a run without a usable track.
        case laps
    }

    public struct Effort: Sendable, Equatable {
        public let span: Span
        public let distanceMeters: Double
        public let seconds: Double
        public let start: Date
        public let run: RunActivity
        public let basis: Basis

        public var paceSecondsPerKm: Double { seconds / distanceMeters * 1_000 }
    }

    /// The best effort for each distance and duration in `settings`, in that order. Spans no run covers are left out.
    /// `tracks` holds the recorded samples by activity id; runs without one fall back to their laps (distances only).
    public static func curve(
        runs: [RunActivity], tracks: [String: RunningTrack], today: CalendarDay, calendar: Calendar,
        settings: Settings = .init()
    ) -> [Effort] {
        let oldest = today.adding(days: -settings.windowDays, calendar: calendar)
        let recent = RunDeduplication.removingDuplicates(runs).filter { run in
            let day = CalendarDay(run.startedAt, calendar: calendar)
            return day >= oldest && day <= today
        }
        let efforts = recent.flatMap { run in
            let fromTrack = tracks[run.id].map { trackEfforts(in: run, track: $0, settings: settings) } ?? []
            return fromTrack.isEmpty ? lapEfforts(in: run, settings: settings) : fromTrack
        }
        let spans = settings.distancesMeters.map(Span.meters) + settings.durationsSeconds.map(Span.seconds)
        return spans.compactMap { span in
            efforts.filter { $0.span == span }.min { isBetter($0, than: $1) }
        }
    }

    // MARK: - Track

    private struct Point {
        let time: Double
        let meters: Double
        let altitude: Double?
    }

    private static func trackEfforts(in run: RunActivity, track: RunningTrack, settings: Settings) -> [Effort] {
        let segments = segments(of: track, settings: settings)
        var best: [Span: Effort] = [:]
        func keep(_ effort: Effort) {
            if let current = best[effort.span], !isBetter(effort, than: current) { return }
            best[effort.span] = effort
        }
        for points in segments {
            for target in settings.distancesMeters {
                distanceWindows(points, target: target) { from, next in
                    if let effort = effort(.meters(target), from: from, to: next, run: run, settings: settings) {
                        keep(effort)
                    }
                }
            }
            for target in settings.durationsSeconds {
                durationWindows(points, target: target) { from, next in
                    if let effort = effort(.seconds(target), from: from, to: next, run: run, settings: settings) {
                        keep(effort)
                    }
                }
            }
        }
        return Array(best.values)
    }

    /// Samples with a distance, in time order, one per instant.
    private static func points(of track: RunningTrack) -> [Point] {
        var seen: Set<Date> = []
        return track.samples
            .filter { $0.date.timeIntervalSinceReferenceDate.isFinite }
            .sorted { $0.date < $1.date }
            .filter { seen.insert($0.date).inserted }
            .compactMap { sample -> Point? in
                guard let meters = sample.distanceMeters, meters.isFinite, meters >= 0 else { return nil }
                let altitude = sample.altitudeMeters.flatMap { $0.isFinite ? $0 : nil }
                return Point(time: sample.date.timeIntervalSinceReferenceDate, meters: meters, altitude: altitude)
            }
    }

    /// Continuous stretches of the track with the timer running and no pause or GPS jump inside.
    private static func segments(of track: RunningTrack, settings: Settings) -> [[Point]] {
        let points = points(of: track)
        let timer = track.boundaries.filter { $0.kind == .timerStart || $0.kind == .timerStop }
            .sorted { $0.date < $1.date }
            .map { (time: $0.date.timeIntervalSinceReferenceDate, running: $0.kind == .timerStart) }
        func timerRunning(between start: Double, and end: Double) -> Bool {
            // Any timer event strictly inside the interval, or a stopped timer at its start, breaks it.
            guard !timer.contains(where: { $0.time > start && $0.time < end }) else { return false }
            return timer.last(where: { $0.time <= start })?.running ?? true
        }

        var result: [[Point]] = []
        var current: [Point] = []
        var stoppedSince: Int?
        func close() {
            if current.count >= 2 { result.append(current) }
            current = []
            stoppedSince = nil
        }
        for (from, next) in zip(points, points.dropFirst()) {
            let seconds = next.time - from.time
            let meters = next.meters - from.meters
            guard seconds > 0, seconds <= settings.maximumSampleGapSeconds, meters >= 0,
                  meters / seconds <= settings.maximumSpeedMetersPerSecond,
                  timerRunning(between: from.time, and: next.time) else {
                close()
                continue
            }
            if current.isEmpty { current = [from] }
            current.append(next)
            if meters / seconds < settings.stopSpeedMetersPerSecond {
                let since = stoppedSince ?? current.count - 2
                stoppedSince = since
                if next.time - current[since].time >= settings.stopSeconds {
                    // Keep what was run before the stop, start again from its last sample.
                    let before = Array(current[...since])
                    let last = next
                    current = before
                    close()
                    current = [last]
                }
            } else {
                stoppedSince = nil
            }
        }
        close()
        return result
    }

    /// Calls `body` with the start and end of the shortest window covering `target` metres that ends at each sample.
    private static func distanceWindows(_ points: [Point], target: Double, body: (Point, Point) -> Void) {
        var start = 0
        for end in points.indices.dropFirst() {
            while start + 1 < end, points[end].meters - points[start + 1].meters >= target { start += 1 }
            let wanted = points[end].meters - target
            guard wanted >= points[start].meters else { continue }
            body(interpolated(points[start], points[start + 1], meters: wanted), points[end])
        }
    }

    /// Calls `body` with the start and end of the window of exactly `target` seconds that ends at each sample.
    private static func durationWindows(_ points: [Point], target: Double, body: (Point, Point) -> Void) {
        var start = 0
        for end in points.indices.dropFirst() {
            let wanted = points[end].time - target
            guard wanted >= points[0].time else { continue }
            while start + 1 < end, points[start + 1].time <= wanted { start += 1 }
            body(interpolated(points[start], points[start + 1], time: wanted), points[end])
        }
    }

    private static func interpolated(_ from: Point, _ next: Point, meters: Double) -> Point {
        let fraction = next.meters > from.meters ? (meters - from.meters) / (next.meters - from.meters) : 0
        return point(from, next, fraction: fraction)
    }

    private static func interpolated(_ from: Point, _ next: Point, time: Double) -> Point {
        let fraction = next.time > from.time ? (time - from.time) / (next.time - from.time) : 0
        return point(from, next, fraction: fraction)
    }

    private static func point(_ from: Point, _ next: Point, fraction: Double) -> Point {
        let mix = { (first: Double, second: Double) in first + (second - first) * fraction }
        let altitude = from.altitude.flatMap { first in next.altitude.map { mix(first, $0) } }
        return Point(time: mix(from.time, next.time), meters: mix(from.meters, next.meters), altitude: altitude)
    }

    private static func effort(
        _ span: Span, from: Point, to next: Point, run: RunActivity, settings: Settings
    ) -> Effort? {
        let meters = next.meters - from.meters
        let seconds = next.time - from.time
        let descent = from.altitude.flatMap { first in next.altitude.map { first - $0 } }
        guard isUsable(meters: meters, seconds: seconds, netDescent: descent, settings: settings) else { return nil }
        return Effort(span: span, distanceMeters: meters, seconds: seconds,
                      start: Date(timeIntervalSinceReferenceDate: from.time), run: run, basis: .track)
    }

    // MARK: - Laps

    /// Contiguous whole laps adding up to a target distance. Laps with a pause inside break the run.
    private static func lapEfforts(in run: RunActivity, settings: Settings) -> [Effort] {
        guard let laps = run.laps, !laps.isEmpty else { return [] }
        var groups: [[(lap: RunLap, start: Double)]] = [[]]
        var offset = 0.0
        for lap in laps {
            let elapsed = lap.elapsedSeconds ?? lap.durationSeconds
            if elapsed > lap.durationSeconds + 1 || lap.distanceMeters <= 0 || lap.durationSeconds <= 0 {
                groups.append([])
            } else {
                groups[groups.count - 1].append((lap, offset))
            }
            offset += elapsed
        }
        var best: [Double: Effort] = [:]
        for group in groups {
            for first in group.indices {
                var meters = 0.0
                var seconds = 0.0
                var gain = 0.0
                var loss = 0.0
                for entry in group[first...] {
                    meters += entry.lap.distanceMeters
                    seconds += entry.lap.durationSeconds
                    gain += entry.lap.elevationGainMeters ?? 0
                    loss += entry.lap.elevationLossMeters ?? 0
                    guard let target = settings.distancesMeters.first(where: {
                        abs($0 - meters) <= settings.lapDistanceToleranceMeters
                    }) else { continue }
                    guard isUsable(meters: meters, seconds: seconds, netDescent: loss - gain, settings: settings),
                          seconds < best[target]?.seconds ?? .infinity else { continue }
                    best[target] = Effort(
                        span: .meters(target), distanceMeters: meters, seconds: seconds,
                        start: run.startedAt.addingTimeInterval(group[first].start), run: run, basis: .laps
                    )
                }
            }
        }
        return Array(best.values)
    }

    // MARK: - Checks

    private static func isUsable(meters: Double, seconds: Double, netDescent: Double?, settings: Settings) -> Bool {
        guard meters.isFinite, meters > 0, seconds.isFinite, seconds > 0,
              settings.plausiblePaceSecondsPerKm.contains(seconds / meters * 1_000) else { return false }
        return (netDescent ?? 0) / (meters / 1_000) <= settings.maximumNetDescentPerKm
    }

    /// Faster pace wins; ties keep the earlier effort.
    private static func isBetter(_ effort: Effort, than other: Effort) -> Bool {
        (effort.paceSecondsPerKm, effort.start) < (other.paceSecondsPerKm, other.start)
    }
}
