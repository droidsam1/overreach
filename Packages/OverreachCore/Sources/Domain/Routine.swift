import Foundation

/// How one exercise is trained in one routine, overriding its own progression settings there. It lets a block's
/// routine prescribe e.g. 5 × 3 for a lift that is 3 × 10 elsewhere. Still no loads: the engine sets them.
public struct RoutinePrescription: Hashable, Codable, Sendable {
    public var exerciseID: UUID
    public var scheme: ProgressionScheme
    public var restSeconds: Int?

    public init(exerciseID: UUID, scheme: ProgressionScheme, restSeconds: Int? = nil) {
        self.exerciseID = exerciseID
        self.scheme = scheme
        self.restSeconds = restSeconds
    }
}

/// Timed sets for a hold in one routine (`sets` × `seconds`), the start of the hold progression (ADR-0053).
public struct RoutineHold: Hashable, Codable, Sendable {
    public var exerciseID: UUID
    public var sets: Int
    public var seconds: Int

    public init(exerciseID: UUID, sets: Int, seconds: Int) {
        self.exerciseID = exerciseID
        self.sets = sets
        self.seconds = seconds
    }
}

/// A measurable target for a skill routine. The ordered exercises describe progression levels; otherwise the
/// target is a hold duration or repetition count for one exercise. Optional so backups predating goals still read.
public struct SkillGoal: Hashable, Codable, Sendable {
    public enum Measure: String, Codable, Hashable, Sendable { case holdSeconds, reps, level }

    public var measure: Measure
    /// Exercise measured for hold-time or repetition goals.
    public var exerciseID: UUID?
    /// Ordered variation exercises for a progression-level goal, easiest first.
    public var levels: [UUID]?
    /// Seconds, repetitions, or a 1-based level, according to `measure`.
    public var target: Int

    public init(measure: Measure, exerciseID: UUID? = nil, levels: [UUID]? = nil, target: Int) {
        self.measure = measure
        self.exerciseID = exerciseID
        self.levels = levels
        self.target = target
    }
}

/// A session template: a name, an optional focus and an ordered list of exercises. It stores no weights or reps:
/// the progression engine prefills them from history when a session starts.
public struct Routine: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var name: String
    /// Focus declared for sessions started from this routine. `nil` = automatic (per exercise).
    public var focus: TrainingFocus?
    /// Exercises in training order, each at most once.
    public private(set) var exerciseIDs: [UUID]
    /// Sets and reps that apply only in this routine, at most one per exercise of the routine.
    public private(set) var prescriptions: [RoutinePrescription]
    /// What the session trains. `nil` (every routine saved before kinds existed) is strength.
    public var kind: Kind?
    /// Timed sets for holds of this routine, at most one per exercise of the routine.
    public private(set) var holds: [RoutineHold]
    /// A measurable target for a skill routine. Older routines have none.
    public private(set) var skillGoal: SkillGoal?
    public private(set) var pairs: [ExercisePair]

    public enum Kind: String, Codable, Sendable, CaseIterable {
        case strength, skill, mobility
    }

    public init(
        id: UUID = UUID(), name: String, focus: TrainingFocus? = nil, exerciseIDs: [UUID] = [],
        prescriptions: [RoutinePrescription] = [], kind: Kind? = nil, holds: [RoutineHold] = [],
        skillGoal: SkillGoal? = nil,
        pairs: [ExercisePair] = []
    ) {
        self.id = id
        self.name = name
        self.focus = focus
        self.exerciseIDs = Self.withoutRepeats(exerciseIDs)
        self.prescriptions = []
        self.kind = kind
        self.holds = []
        self.skillGoal = Self.validSkillGoal(skillGoal, kind: kind, exerciseIDs: self.exerciseIDs)
        self.pairs = []
        setPrescriptions(prescriptions)
        setHolds(holds)
        _ = setPairs(pairs)
    }

    public var effectiveKind: Kind { kind ?? .strength }

    public func hold(for exerciseID: UUID) -> RoutineHold? {
        holds.first { $0.exerciseID == exerciseID }
    }

    /// Keeps one hold per exercise (the last wins), only for exercises of the routine.
    public mutating func setHolds(_ list: [RoutineHold]) {
        let byExercise = Dictionary(list.map { ($0.exerciseID, $0) }, uniquingKeysWith: { _, last in last })
        holds = exerciseIDs.compactMap { byExercise[$0] }
    }

    /// The scheme this routine prescribes for an exercise, if any.
    public func prescription(for exerciseID: UUID) -> ProgressionScheme? {
        prescriptionDetails(for: exerciseID)?.scheme
    }

    public func prescriptionDetails(for exerciseID: UUID) -> RoutinePrescription? {
        prescriptions.first { $0.exerciseID == exerciseID }
    }

    /// Keeps one prescription per exercise (the last wins), only for exercises of the routine.
    public mutating func setPrescriptions(_ list: [RoutinePrescription]) {
        let byExercise = Dictionary(list.map { ($0.exerciseID, $0) }, uniquingKeysWith: { _, last in last })
        prescriptions = exerciseIDs.compactMap { byExercise[$0] }
    }

    /// A routine with the name, focus and exercise order of a past session.
    public init(from session: StrengthSession) {
        let order = session.entries.map(\.exerciseID)
        self.init(name: session.name, focus: session.focus, exerciseIDs: order,
                  pairs: (session.pairs ?? []).filter { ExercisePair.valid([$0], in: order) })
    }

    /// Sets the exercises; prescriptions of removed exercises are dropped.
    public mutating func setExercises(_ ids: [UUID]) {
        exerciseIDs = Self.withoutRepeats(ids)
        setPrescriptions(prescriptions)
        setHolds(holds)
        skillGoal = Self.validSkillGoal(skillGoal, kind: kind, exerciseIDs: exerciseIDs)
        pairs = pairs.filter { ExercisePair.valid([$0], in: exerciseIDs) }
    }

    private static func validSkillGoal(
        _ goal: SkillGoal?, kind: Kind?, exerciseIDs: [UUID]
    ) -> SkillGoal? {
        guard let goal, kind == .skill else { return nil }
        switch goal.measure {
        case .holdSeconds:
            guard let id = goal.exerciseID, exerciseIDs.contains(id),
                  (1...600).contains(goal.target) else { return nil }
        case .reps:
            guard let id = goal.exerciseID, exerciseIDs.contains(id),
                  (1...50).contains(goal.target) else { return nil }
        case .level:
            guard let levels = goal.levels, levels.count >= 2, Set(levels).count == levels.count,
                  levels.allSatisfy(exerciseIDs.contains), (1...levels.count).contains(goal.target) else { return nil }
        }
        return goal
    }

    @discardableResult
    public mutating func setPairs(_ list: [ExercisePair]) -> Bool {
        guard ExercisePair.valid(list, in: exerciseIDs) else { return false }
        pairs = list
        return true
    }

    private static func withoutRepeats(_ ids: [UUID]) -> [UUID] {
        var seen: Set<UUID> = []
        return ids.filter { seen.insert($0).inserted }
    }
}

extension Routine {
    private enum CodingKeys: String, CodingKey {
        case id, name, focus, exerciseIDs, prescriptions, kind, holds, skillGoal, pairs
    }

    /// Tolerant decoding (ADR-0018): routines saved before prescriptions existed have none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let pairs = try container.decodeIfPresent([ExercisePair].self, forKey: .pairs) ?? []
        let order = try container.decode([UUID].self, forKey: .exerciseIDs)
        guard ExercisePair.valid(pairs, in: order) else {
            throw DecodingError.dataCorruptedError(
                forKey: .pairs, in: container,
                debugDescription: "Invalid exercise pairs")
        }
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            name: try container.decode(String.self, forKey: .name),
            focus: try container.decodeIfPresent(TrainingFocus.self, forKey: .focus),
            exerciseIDs: try container.decode([UUID].self, forKey: .exerciseIDs),
            prescriptions: try container.decodeIfPresent([RoutinePrescription].self, forKey: .prescriptions) ?? [],
            kind: try container.decodeIfPresent(Kind.self, forKey: .kind),
            holds: try container.decodeIfPresent([RoutineHold].self, forKey: .holds) ?? [],
            skillGoal: try container.decodeIfPresent(SkillGoal.self, forKey: .skillGoal), pairs: pairs
        )
    }
}
