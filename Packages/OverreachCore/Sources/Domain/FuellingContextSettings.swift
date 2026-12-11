/// Optional, explicitly supplied recovery context. No screening score or diagnosis (ADR-0059).
import Foundation

public struct FuellingContextSettings: Hashable, Codable, Sendable {
    public var cuesDisabled: Bool = false
    /// Confirmed complete period records since this day; absence of imported data is not confirmation.
    public var cycleRecordsCompleteFrom: CalendarDay?
    public var previouslyIrregular: Bool = false
    public var pregnancyOrBreastfeeding: Bool = false
    /// A concern the person reports, never inferred from body mass or a screening questionnaire.
    public var needsClinician: Bool = false

    public init() {}
}
