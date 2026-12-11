import Domain
import Foundation

/// Compares consecutive two-week medians. Evidence: `body-mass-trend` (heuristic).
public enum BodyMassTrend {
    public struct Result: Equatable, Sendable {
        public let isDeclining: Bool
        public let evidence: EvidenceReference
    }

    /// Returns no result when data is insufficient or an intentional change is active through the selected day.
    public static func evaluate(
        readings: [BodyMassReading],
        on day: CalendarDay,
        intentionalChangeUntil: CalendarDay? = nil,
        calendar: Calendar = .current
    ) -> Result? {
        if let intentionalChangeUntil, day <= intentionalChangeUntil { return nil }
        let windows = PerformanceComparison(through: day, days: 14, calendar: calendar)
        var recent: [Double] = []
        var earlier: [Double] = []
        for reading in readings where reading.kilograms.isFinite && reading.kilograms > 0 {
            if windows.current.contains(reading.day) { recent.append(reading.kilograms) }
            if windows.previous.contains(reading.day) { earlier.append(reading.kilograms) }
        }
        guard recent.count + earlier.count >= 4,
              let recentMedian = PerformanceComparison.median(recent),
              let earlierMedian = PerformanceComparison.median(earlier)
        else { return nil }

        // Include exactly 2% when the floating-point product rounds down.
        let declineThreshold = (earlierMedian * 0.98).nextUp
        return Result(
            isDeclining: recentMedian <= declineThreshold,
            evidence: EvidenceReference(key: "body-mass-trend", level: .heuristic)
        )
    }
}
