import Domain
import Foundation

/// How recovery went over the last 7 days, for deload decisions (`deload-recovery-signals`). It counts sustained
/// signals, not single bad days: the daily readiness light already handles a single day.
public struct RecoveryTrend: Hashable, Sendable {
    /// What the athlete said about unusual stress in the last `stressWindowDays` (`deload-life-stress`).
    /// Only an answer counts: nothing is inferred from the device.
    public enum LifeStress: Hashable, Sendable {
        /// The latest answer was yes.
        case reported
        /// The latest answer was no.
        case denied
        /// No answer, or only "not sure" or "skip".
        case unanswered
    }

    /// Days whose 7-day HRV trend was below the personal range (one HRV statistic, ADR-0024).
    public var hrvTrendLowDays = 0
    /// Days with resting HR at least the configured rise above its 60-day mean.
    public var restingHeartRateHighDays = 0
    /// Nights under the short-sleep threshold.
    public var shortSleepNights = 0
    /// Check-ins with low energy or high soreness.
    public var poorWellbeingCheckIns = 0
    /// A check-in marked sick: return to training gradually instead of deloading (`illness-return`).
    public var sickRecently = false
    public var lifeStress = LifeStress.unanswered
    /// Days whose HRV or resting HR deviation the athlete attributed to a named cause (alcohol, a late meal, heat,
    /// travel, a poor night). They stay visible but add nothing to the signal counts above (ADR-0049).
    public var attributedDays = 0
    /// Self-rated stress (1–5) over the last `stressWindowDays`; `nil` until `minimumScaleAnswers` answers exist.
    public var stressScale: ScaleTrend?
    /// Self-rated sleep quality (1–5) over the same window, with the same minimum.
    public var sleepQualityScale: ScaleTrend?

    /// The average of a 1–5 self-rating over the window.
    public struct ScaleTrend: Hashable, Sendable {
        public let average: Double
        public let answers: Int
    }

    public init(
        hrvTrendLowDays: Int = 0, restingHeartRateHighDays: Int = 0, shortSleepNights: Int = 0,
        poorWellbeingCheckIns: Int = 0, sickRecently: Bool = false, lifeStress: LifeStress = .unanswered
    ) {
        self.hrvTrendLowDays = hrvTrendLowDays
        self.restingHeartRateHighDays = restingHeartRateHighDays
        self.shortSleepNights = shortSleepNights
        self.poorWellbeingCheckIns = poorWellbeingCheckIns
        self.sickRecently = sickRecently
        self.lifeStress = lifeStress
    }

    public static let windowDays = 7
    /// Stress answers older than this say nothing about now.
    public static let stressWindowDays = 14
    /// Fewest scale answers before the trend is shown or used.
    public static let minimumScaleAnswers = 5

    /// - Parameters:
    ///   - history: merged daily metrics covering at least the readiness baseline before the window (60 days).
    ///   - checkIns: check-ins of the last `stressWindowDays` days; the 7-day window counts for everything but the
    ///     stress answer.
    ///   - cycle: menstrual events and tracking mode. Each day is judged with its own phase estimate, so the deload
    ///     signals use phase-aware baselines like the readiness light (`cycle-phase-baselines`).
    public static func assess(
        today: CalendarDay, history: [DailyMetrics], checkIns: [CheckIn],
        settings: ReadinessRules.Settings = ReadinessRules.Settings(), cycle: CycleContext? = nil,
        calendar: Calendar = .current
    ) -> RecoveryTrend {
        let window = (0..<windowDays).map { today.adding(days: -$0, calendar: calendar) }
        var trend = RecoveryTrend()

        // A day whose deviation the athlete explained by a named cause is shown but not counted (ADR-0049).
        let attributed = Set(
            checkIns.filter { $0.deviationCause?.isExplanation == true }.map(\.day)
        )

        // Each day judged as the readiness light judges it (same baselines, one HRV statistic: ADR-0024), without
        // the check-in, which is counted separately below.
        for day in window {
            let reasons = ReadinessRules.readiness(
                today: day, history: history.filter { $0.day <= day }, checkIn: nil, settings: settings,
                cycle: cycle, calendar: calendar
            ).reasons
            // Low HRV that the readiness light reads as the cycle (no phase baseline yet) is not counted either.
            let explainedByCycle = reasons.contains(.hrvMayReflectCycle)
            let explainedByCause = attributed.contains(day)
            if explainedByCause, reasons.contains(where: Self.isDeviation) { trend.attributedDays += 1 }
            for reason in reasons {
                switch reason {
                case .hrvBelowBaseline:
                    trend.hrvTrendLowDays += explainedByCycle || explainedByCause ? 0 : 1
                case .restingHeartRateElevated: trend.restingHeartRateHighDays += explainedByCause ? 0 : 1
                case .shortSleep: trend.shortSleepNights += 1
                default: break
                }
            }
        }

        let windowSet = Set(window)
        for checkIn in checkIns where windowSet.contains(checkIn.day) {
            if checkIn.isSick { trend.sickRecently = true }
            let lowEnergy = checkIn.energy.map { $0 <= settings.lowEnergy } ?? false
            let sore = checkIn.soreness.map { $0 >= settings.highSoreness } ?? false
            if lowEnergy || sore { trend.poorWellbeingCheckIns += 1 }
        }
        let stressWindow = Set((0..<stressWindowDays).map { today.adding(days: -$0, calendar: calendar) })
        let recent = checkIns.filter { stressWindow.contains($0.day) }
        let answered = recent.sorted { $0.day > $1.day }.compactMap(\.reportsLifeStress).first
        if let answered { trend.lifeStress = answered ? .reported : .denied }
        trend.stressScale = scaleTrend(recent.compactMap(\.stress))
        trend.sleepQualityScale = scaleTrend(recent.compactMap(\.sleepQuality))
        return trend
    }

    private static func isDeviation(_ reason: ReadinessReason) -> Bool {
        switch reason {
        case .hrvBelowBaseline, .restingHeartRateElevated: true
        default: false
        }
    }

    private static func scaleTrend(_ values: [Int]) -> ScaleTrend? {
        guard values.count >= minimumScaleAnswers else { return nil }
        return ScaleTrend(average: Double(values.reduce(0, +)) / Double(values.count), answers: values.count)
    }
}
