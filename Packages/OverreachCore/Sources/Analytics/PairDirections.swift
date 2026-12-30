/// How many matched-pair differences fall on each side of zero. A zero difference is on neither.
public struct PairDirections: Equatable, Sendable {
    public let higher: Int
    public let lower: Int

    init(_ differences: [Double]) {
        higher = differences.count { $0 > 0 }
        lower = differences.count { $0 < 0 }
    }
}
