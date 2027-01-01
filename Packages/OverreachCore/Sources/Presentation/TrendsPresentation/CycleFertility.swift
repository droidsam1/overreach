import Analytics
import Domain
import Foundation
import PresentationKit

/// The fertile window as the cycle screens word it (`docs/design/cycle-implementation.md` S7). It comes only from a
/// logged LH test, never from dates, and no day is ever called safe.
public struct CycleFertility: Equatable, Sendable {
    /// `nil` when the tests are misleading and no window is shown.
    public let days: ClosedRange<CalendarDay>?
    public let title: String
    /// What a day of the window is called.
    public let dayLabel: String?
    /// Always shown with the title.
    public let warnings: [String]
    public let evidence: String

    init?(_ record: CycleRecord, history: CycleHistory, dates: CycleDateText, calendar: Calendar) {
        let result = FertileWindow.evaluate(
            history: history, birthYear: record.profile.birthYear, mode: record.profile.cycleTracking,
            pregnancyOrBreastfeeding: record.profile.isPregnantOrBreastfeeding, calendar: calendar
        )
        switch result {
        case .likelyFertile(let window):
            days = window
            title = L10n.format("Likely fertile: {1} to {2}", dates(window.lowerBound), dates(window.upperBound))
            dayLabel = L10n.text("Likely fertile")
        case .mayHaveBeenFertile(let window):
            days = window
            title = L10n.format(
                "May have been fertile: {1} to {2}", dates(window.lowerBound), dates(window.upperBound)
            )
            dayLabel = L10n.text("May have been fertile")
        case .misleadingTests:
            days = nil
            title = L10n.text("No fertile window is shown")
            dayLabel = nil
        case .unavailable:
            return nil
        }
        warnings =
            days == nil
            ? [
                L10n.text(
                    "Your LH tests were positive on many days, or positive again after a negative one. PCOS and "
                        + "perimenopause can make these tests misleading."
                ),
                L10n.text("No day is safe: this is not contraception."),
            ]
            : [
                L10n.text("An estimate from your LH test, not medical advice and not contraception."),
                L10n.text("Other days, before or after these, may also be fertile."),
                L10n.text("Days outside this window are not safe."),
            ]
        evidence = L10n.format("Evidence: {1}", FertileWindow.evidence.level.displayName)
    }
}
