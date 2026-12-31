/// What a `CycleSource` returned, and whether it is the whole picture.
public struct CycleReading: Hashable, Sendable {
    public var events: [MenstrualEvent]
    /// `false` after a failed read that may work later: bleeding may be missing, so nothing may be concluded from
    /// its absence.
    public var isComplete: Bool

    public init(events: [MenstrualEvent], isComplete: Bool = true) {
        self.events = events
        self.isComplete = isComplete
    }
}

/// Thrown by a `CycleSource` that cannot be read on this install at all (no Health data on the device, or a
/// signature without the HealthKit entitlement). It is not a failed read: there is nothing to miss.
public struct CycleSourceUnavailable: Error, Sendable {
    public init() {}
}
