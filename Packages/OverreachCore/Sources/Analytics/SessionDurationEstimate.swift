import Domain

/// Shared straight-set estimate. No equipment/setup or unlisted warm-up time is known.
public enum SessionDurationEstimate {
    public static let evidence = EvidenceReference(key: "plan-duration-estimate", level: .heuristic)

    public static func seconds(
        setDurations: [Double?], restSeconds: Int, unilateral: Bool = false
    ) -> Double {
        let work = setDurations.reduce(0.0) { total, duration in
            let valid = duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            return total + (valid ?? 30) * (unilateral ? 2 : 1)
        }
        return work + Double(max(0, restSeconds)) * Double(max(0, setDurations.count - 1))
    }
}
