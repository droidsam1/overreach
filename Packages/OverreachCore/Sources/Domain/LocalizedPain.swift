import Foundation

/// One localized pain or soreness area reported in the daily check-in (ADR-0051). Every field is optional so the
/// block can be partly answered and so stored check-ins stay readable (ADR-0018). An unknown value written by a newer
/// version decodes as `nil` instead of failing the check-in.
public struct LocalizedPain: Hashable, Codable, Sendable {
    public enum Zone: String, Codable, CaseIterable, Sendable {
        case neckUpperBack, shoulder, elbowWristHand, lowerBack, hipGroin, thigh, knee, shinCalfAchilles, ankleFoot

        /// Zones that load-bear when running.
        public var isLowerLimb: Bool {
            switch self {
            case .hipGroin, .thigh, .knee, .shinCalfAchilles, .ankleFoot: true
            case .neckUpperBack, .shoulder, .elbowWristHand, .lowerBack: false
            }
        }
    }

    public enum Side: String, Codable, CaseIterable, Sendable { case left, right, both }

    /// Spread through the muscle, or one specific spot.
    public enum Extent: String, Codable, CaseIterable, Sendable { case diffuse, focal }

    public enum Quality: String, Codable, CaseIterable, Sendable { case dullAche, sharp, tinglingOrNumb, swollen }

    public enum Onset: String, Codable, CaseIterable, Sendable { case suddenDuringSession, gradual }

    public enum RedFlag: String, Codable, CaseIterable, Comparable, Sendable {
        case cannotBearWeight, pointOnBone, nightOrRestPain, numbnessOrWeakness, lockingOrGivingWay
        case darkUrineAfterSevereSoreness, feverWithJointPain, saddleNumbnessOrBladderChange

        public static func < (lhs: RedFlag, rhs: RedFlag) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public static let severityScale = 0...10

    public var zone: Zone?
    public var side: Side?
    public var extent: Extent?
    public var quality: Quality?
    public var onset: Onset?
    /// 0–10, at the worst moment of the activity.
    public var severityDuringActivity: Int?
    public var settledOvernight: Bool?
    /// Stiffness in that spot that lasts over 30 minutes after waking.
    public var morningStiffness: Bool?
    public var limitsMovement: Bool?
    public var worseThanYesterday: Bool?
    /// Stored sorted and without repeats; read it through `redFlagSet`.
    public private(set) var redFlags: [RedFlag]?

    public init(
        zone: Zone? = nil, side: Side? = nil, extent: Extent? = nil, quality: Quality? = nil, onset: Onset? = nil,
        severityDuringActivity: Int? = nil, settledOvernight: Bool? = nil, morningStiffness: Bool? = nil,
        limitsMovement: Bool? = nil, worseThanYesterday: Bool? = nil, redFlags: Set<RedFlag> = []
    ) {
        self.zone = zone
        self.side = side
        self.extent = extent
        self.quality = quality
        self.onset = onset
        self.severityDuringActivity = severityDuringActivity.map(Self.clamped)
        self.settledOvernight = settledOvernight
        self.morningStiffness = morningStiffness
        self.limitsMovement = limitsMovement
        self.worseThanYesterday = worseThanYesterday
        self.redFlags = redFlags.isEmpty ? nil : redFlags.sorted()
    }

    public var redFlagSet: Set<RedFlag> {
        get { Set(redFlags ?? []) }
        set { redFlags = newValue.isEmpty ? nil : newValue.sorted() }
    }

    /// A focal spot, or a sharp, tingling, numb or swollen feeling, needs the follow-up questions. Diffuse dull
    /// soreness is read as muscle soreness.
    public var needsFollowUp: Bool {
        if extent == .focal { return true }
        guard let quality else { return false }
        return quality != .dullAche
    }

    private static func clamped(_ value: Int) -> Int {
        min(severityScale.upperBound, max(severityScale.lowerBound, value))
    }

    private enum CodingKeys: String, CodingKey {
        case zone, side, extent, quality, onset, severityDuringActivity, settledOvernight, morningStiffness
        case limitsMovement, worseThanYesterday, redFlags
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        zone = try? container.decodeIfPresent(Zone.self, forKey: .zone)
        side = try? container.decodeIfPresent(Side.self, forKey: .side)
        extent = try? container.decodeIfPresent(Extent.self, forKey: .extent)
        quality = try? container.decodeIfPresent(Quality.self, forKey: .quality)
        onset = try? container.decodeIfPresent(Onset.self, forKey: .onset)
        severityDuringActivity = (try? container.decodeIfPresent(Int.self, forKey: .severityDuringActivity))
            .map(Self.clamped)
        settledOvernight = try? container.decodeIfPresent(Bool.self, forKey: .settledOvernight)
        morningStiffness = try? container.decodeIfPresent(Bool.self, forKey: .morningStiffness)
        limitsMovement = try? container.decodeIfPresent(Bool.self, forKey: .limitsMovement)
        worseThanYesterday = try? container.decodeIfPresent(Bool.self, forKey: .worseThanYesterday)
        let raw = (try? container.decodeIfPresent([String].self, forKey: .redFlags)) ?? []
        let known = Set(raw.compactMap(RedFlag.init(rawValue:)))
        redFlags = known.isEmpty ? nil : known.sorted()
    }
}
