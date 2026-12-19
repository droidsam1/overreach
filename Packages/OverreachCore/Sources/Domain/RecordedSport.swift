/// A recorded training discipline in a compact calendar marker.
public enum RecordedSport: Hashable, Sendable, CaseIterable {
    case strength, running, cycling, swimming
}

extension CardioActivity.Kind {
    public var recordedSport: RecordedSport {
        self == .swimming ? .swimming : .cycling
    }
}
