/// A recorded training discipline in a compact calendar marker.
public enum RecordedSport: Hashable, Sendable, CaseIterable {
    case strength, running, cycling, swimming

    /// Distinct recorded sports in the order used by compact day markers.
    public static func orderedUnique(_ sports: some Sequence<RecordedSport>) -> [RecordedSport] {
        let included = Set(sports)
        return allCases.filter(included.contains)
    }
}

extension CardioActivity.Kind {
    public var recordedSport: RecordedSport {
        switch self {
        case .cycling, .indoorCycling: .cycling
        case .swimming: .swimming
        }
    }
}
