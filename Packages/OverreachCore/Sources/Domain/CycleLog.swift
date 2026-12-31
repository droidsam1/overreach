/// Bleeding the person logged for a day. Levels share their names with `MenstrualFlow`.
public enum LoggedFlow: String, Codable, Sendable, CaseIterable {
    /// `noFlow` rather than `none`, which would clash with `Optional.none`.
    case noFlow, spotting, unspecified, light, medium, heavy

    /// The flow of the menstrual event this log creates; `nil` when it is not a period day (spotting included).
    var menstrualFlow: MenstrualFlow? {
        switch self {
        case .noFlow, .spotting: nil
        case .unspecified: .unspecified
        case .light: .light
        case .medium: .medium
        case .heavy: .heavy
        }
    }
}

/// The answer to "Did you miss logging a period?" about a long cycle.
public enum LongCycleAnswer: String, Codable, Sendable {
    case realCycle, missedLog
}

/// Signs about bleeding the person can tick on a day.
public enum BleedingSign: String, Codable, Sendable, CaseIterable {
    case soakingHourly, faintOrDizzy, largeClots, doubleProtection, changingEvery2h, flooding, stopsActivities
}

public enum LHTestResult: String, Codable, Sendable {
    case positive, negative
}

/// The session option chosen on Today for a day with symptoms.
public enum CycleSessionOption: String, Codable, Sendable {
    case keep, byEffort, fewerSets, easyRun, rest
}

/// What the person logged about their cycle on one day. Every answer is optional.
public struct CycleDayLog: Hashable, Codable, Sendable {
    public var day: CalendarDay
    /// `nil`: not answered.
    public var flow: LoggedFlow?
    public var isPeriodStart: Bool
    /// Each 0 (none) … 3 (severe).
    public var symptoms: CycleSymptoms?
    public var lhTest: LHTestResult?
    public var bleedingSigns: Set<BleedingSign>?
    public var note: String?
    /// Set on the start day that closes a long cycle.
    public var longCycle: LongCycleAnswer?
    public var sessionOption: CycleSessionOption?

    public init(
        day: CalendarDay, flow: LoggedFlow? = nil, isPeriodStart: Bool = false, symptoms: CycleSymptoms? = nil,
        lhTest: LHTestResult? = nil, bleedingSigns: Set<BleedingSign>? = nil, note: String? = nil,
        longCycle: LongCycleAnswer? = nil, sessionOption: CycleSessionOption? = nil
    ) {
        self.day = day
        self.flow = flow
        self.isPeriodStart = isPeriodStart
        self.symptoms = symptoms
        self.lhTest = lhTest
        self.bleedingSigns = bleedingSigns
        self.note = note
        self.longCycle = longCycle
        self.sessionOption = sessionOption
    }
}

/// The cycle log kept on the device, one entry per day.
public protocol CycleLogRepository: Sendable {
    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog]
    /// Replaces the log of that day.
    func save(_ log: CycleDayLog) async throws
    func deleteCycleLog(on day: CalendarDay) async throws
    func deleteAllCycleLogs() async throws
}
