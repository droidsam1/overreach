/// Age for the cycle rules, from a birth year only (`docs/design/cycle-implementation.md` S1).
public struct CycleAge: Hashable, Sendable {
    /// `current year − birthYear − 1`, so nobody under 18 counts as 18. Every age rule but the age-50 limits.
    public let years: Int
    /// `current year − birthYear`: the age-50 limits.
    public let yearsForUpperLimit: Int
    /// From this age there is no date range and no fertile window.
    public static let upperLimit = 50

    public init?(birthYear: Int?, year: Int) {
        guard let birthYear else { return nil }
        years = year - birthYear - 1
        yearsForUpperLimit = year - birthYear
    }

    public var reachesUpperLimit: Bool { yearsForUpperLimit >= Self.upperLimit }
}
