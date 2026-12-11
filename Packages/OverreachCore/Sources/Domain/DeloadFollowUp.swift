/// A neutral, optional account of how the athlete feels after an accepted week. It does not evaluate efficacy.
public struct DeloadFollowUp: Hashable, Codable, Sendable {
    public enum Answer: String, Hashable, Codable, Sendable, CaseIterable {
        case fresher, aboutTheSame, stillUnusuallyTired, skipped
    }

    public let acceptedOn: CalendarDay
    public private(set) var answer: Answer?
    public private(set) var answeredOn: CalendarDay?

    public init(acceptedOn: CalendarDay) { self.acceptedOn = acceptedOn }

    /// The first answer, including a skip, wins. Replaying a tap cannot change it.
    public mutating func record(_ answer: Answer, on day: CalendarDay) {
        guard self.answer == nil else { return }
        self.answer = answer
        answeredOn = day
    }
}
