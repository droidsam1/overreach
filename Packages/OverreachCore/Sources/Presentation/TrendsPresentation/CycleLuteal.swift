import Analytics
import Domain
import Foundation
import PresentationKit

/// What the cycle screen says after a positive LH test (`docs/design/cycle-implementation.md` S7): the luteal
/// note, never a fertile window.
struct CycleLuteal {
    let isFromTest: Bool
    /// The first day the luteal phase may be named: "likely fertile" has ended.
    private let isDue: Bool
    private let boundary: CalendarDay?
    private let isOverdue: Bool

    init(_ record: CycleRecord, history: CycleHistory, estimate: CyclePhaseEstimate?, calendar: Calendar) {
        let positive = LutealBoundary.positive(
            history: history, mode: record.profile.cycleTracking,
            pregnancyOrBreastfeeding: record.profile.isPregnantOrBreastfeeding
        )
        isFromTest = positive != nil
        isDue = positive.map {
            record.today >= $0.adding(days: LutealBoundary.noteDaysAfterPositive, calendar: calendar)
        } ?? false
        boundary = positive?.adding(days: LutealBoundary.daysAfterPositive, calendar: calendar)
        isOverdue = estimate?.phase == .unknown
    }

    func waits(_ phase: CyclePhase) -> Bool {
        isFromTest && !isDue && (phase == .luteal || phase == .lateLuteal)
    }

    /// `nil` before it is due, and once the period is overdue for the test too.
    func note(_ dates: CycleDateText) -> CycleModel.Note? {
        guard isDue, !isOverdue, let boundary else { return nil }
        return CycleModel.Note(
            text: L10n.format("Luteal phase probably since about {1}", dates(boundary)),
            evidence: L10n.format("Evidence: {1}", LutealBoundary.evidence.level.displayName)
        )
    }
}
