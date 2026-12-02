import Analytics
import Foundation
import PresentationKit

/// "Sleep this week" in Recovery: coverage, short nights and usual sleep over the last 7 days. Shows coverage, not a
/// score, and never says that sleep prevents illness.
public struct WeeklySleepCard: Hashable, Sendable {
    public struct Row: Hashable, Sendable, Identifiable {
        public let label: String
        public let value: String
        public var id: String { label }
    }

    public let rows: [Row]
    /// Guidance when usual sleep is under about 7 h; `nil` otherwise.
    public let tip: String?
    public let footnote: String

    public init(_ week: WeeklySleep) {
        var rows = [
            Row(
                label: L10n.text("Nights with sleep data"),
                value: L10n.format("{1} of {2}", String(week.nightsWithData), String(week.days))
            ),
            Row(
                label: L10n.format("Nights under {1} h", Self.hours(week.shortHours)),
                value: String(week.shortNights)
            ),
        ]
        if let usual = week.usualHours {
            rows.append(Row(label: L10n.text("Usual sleep"), value: Self.duration(usual)))
        }
        self.rows = rows
        tip = week.usualIsBelowGuidance
            ? L10n.format(
                "Most adults do best with {1} h of sleep or more. Protect your sleep in heavier training weeks.",
                Self.hours(week.guidanceHours)
            )
            : nil
        footnote = L10n.format(
            "Last {1} days. Only nights with recorded sleep count; nights without data are not counted as short. "
                + "Individual sleep needs vary.",
            String(week.days)
        )
    }

    private static func hours(_ value: Double) -> String { String(Int(value.rounded())) }

    /// "6 h 30 min", rounded to 5 minutes.
    static func duration(_ hours: Double) -> String {
        let minutes = Int((hours * 12).rounded()) * 5
        let whole = minutes / 60
        let rest = minutes % 60
        if rest == 0 { return L10n.format("{1} h", String(whole)) }
        return L10n.format("{1} h {2} min", String(whole), String(rest))
    }
}
