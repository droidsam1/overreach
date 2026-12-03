import Foundation

/// Routines, exercise settings, blocks, a hybrid goal and planned runs proposed by an AI assistant (ADR-0017,
/// ADR-0054): `overreach.plan`, field reference in `docs/ai-exchange.md`, JSON Schema in
/// `docs/schemas/overreach.plan.v2.schema.json` (`jsonSchema`). Version 1 messages stay readable and mean the same.
/// Every field is optional when decoding, so a reply with a missing field can be explained instead of rejected.
public struct PlanMessage: Codable, Hashable, Sendable {
    public static let formatName = "overreach.plan"
    public static let currentVersion = 2

    public var format: String
    public var version: Int
    public var routines: [RoutineProposal]?
    public var exerciseSettings: [SettingsProposal]?
    /// Training blocks in order, each with the routines it rotates through (issue #34).
    public var blocks: [BlockProposal]?
    /// First day of the first block, `YYYY-MM-DD`. Absent: the day of the import.
    public var startDate: String?
    /// v2: `replace` (default, the v1 behaviour) or `extend` (add after what is planned, remove nothing).
    public var mode: String?
    /// v2: changes to the training goal; absent fields keep their value.
    public var goal: GoalProposal?
    /// v2: planned runs to add, update or remove.
    public var runs: [RunProposal]?
    /// Paths of fields the format does not have (e.g. `routines[0].reps`). Set by `PlanMessageReader`; they are
    /// ignored, and the user and the AI are told.
    public var ignoredFields: [String] = []

    private enum CodingKeys: String, CodingKey {
        case format, version, routines, exerciseSettings, blocks, startDate, mode, goal, runs
    }

    /// A v1 message keeps the v1 meaning: v2 fields in it are reported as ignored, not read.
    public var isExtending: Bool { version >= 2 && mode == "extend" }

    /// Changes to the athlete's goal. Fields left out keep their current value.
    public struct GoalProposal: Codable, Hashable, Sendable {
        public var kind: String?
        public var priority: String?
        public var targetDate: String?
        /// Exercise names from the catalog.
        public var priorityLifts: [String]?
        public var running: RunningGoalProposal?
    }

    public struct RunningGoalProposal: Codable, Hashable, Sendable {
        public var distanceMeters: Int?
        public var targetSeconds: Int?
        public var aimsForPainFree: Bool?
    }

    /// One planned run, on `day` or on `week` and `weekday` of the plan.
    public struct RunProposal: Codable, Hashable, Sendable {
        public var id: String?
        public var day: String?
        public var week: Int?
        public var weekday: String?
        public var purpose: String?
        public var durationMinutes: Int?
        public var distanceMeters: Int?
        public var prescription: RunPrescriptionProposal?
        public var racePriority: String?
        /// Removes the run with this `id`.
        public var remove: Bool?
    }

    public struct RunPrescriptionProposal: Codable, Hashable, Sendable {
        public var repetitions: Int?
        public var recoverySeconds: Int?
        public var intensityBasis: String?
        public var intensityTarget: Int?
    }

    /// A session template. `id` identifies it across replies, so importing a revised routine updates it.
    public struct RoutineProposal: Codable, Hashable, Sendable {
        public var id: String?
        public var name: String?
        public var focus: String?
        /// Exercise names from the catalog, in order.
        public var exercises: [String]?
        /// Sets and reps for exercises of this routine only, e.g. heavier work in a strength block.
        public var prescriptions: [PrescriptionProposal]?
        /// Optional time budget to check in the import preview.
        public var maxDurationMinutes: Int?
    }

    /// A scheme for one exercise of one routine. It wins over the exercise's own settings in that routine.
    public struct PrescriptionProposal: Codable, Hashable, Sendable {
        public var exercise: String?
        public var scheme: SchemeProposal?
        public var restSeconds: Int?
    }

    /// A period with one focus that rotates through some routines.
    public struct BlockProposal: Codable, Hashable, Sendable {
        /// v2: stable key; in extend mode the same key updates that block in place.
        public var id: String?
        public var name: String?
        public var focus: String?
        public var weeks: Int?
        /// Routine ids (or names) of this plan or already in the app, in rotation order.
        public var routines: [String]?
        /// Strength sessions planned each week; absent = one per routine.
        public var sessionsPerWeek: Int?
        /// The preview checks that this block reduces workload relative to the previous block.
        public var isDeload: Bool?
    }

    /// How one exercise progresses. Absent fields keep their current value.
    public struct SettingsProposal: Codable, Hashable, Sendable {
        public var exercise: String?
        public var focus: String?
        public var scheme: SchemeProposal?
        public var incrementKg: Double?
        public var isMainLift: Bool?
    }

    public struct SchemeProposal: Codable, Hashable, Sendable {
        public var type: String?
        public var sets: Int?
        public var minReps: Int?
        public var maxReps: Int?
        public var reps: Int?
        public var repBlocks: [Int]?
        public var targetRPE: Double?
    }

    /// Fields of each object in v1, as in its schema. A test keeps them in line with `jsonSchemaV1`.
    static let fieldsV1: [String: Set<String>] = [
        "plan": ["format", "version", "routines", "exerciseSettings", "blocks", "startDate"],
        "routine": ["id", "name", "focus", "exercises", "prescriptions", "maxDurationMinutes"],
        "prescription": ["exercise", "scheme", "restSeconds"],
        "block": ["name", "focus", "weeks", "routines", "sessionsPerWeek", "isDeload"],
        "exerciseSettings": ["exercise", "focus", "scheme", "incrementKg", "isMainLift"],
        "scheme": ["type", "sets", "minReps", "maxReps", "reps", "repBlocks", "targetRPE"],
    ]

    /// Fields of each object in v2, as in its schema. A test keeps them in line with `jsonSchema`.
    static let fields: [String: Set<String>] = fieldsV1.merging([
        "plan": fieldsV1["plan", default: []].union(["mode", "goal", "runs"]),
        "block": fieldsV1["block", default: []].union(["id"]),
        "goal": ["kind", "priority", "targetDate", "priorityLifts", "running"],
        "runningGoal": ["distanceMeters", "targetSeconds", "aimsForPainFree"],
        "run": ["id", "day", "week", "weekday", "purpose", "durationMinutes", "distanceMeters", "prescription",
                "racePriority", "remove"],
        "runPrescription": ["repetitions", "recoverySeconds", "intensityBasis", "intensityTarget"],
    ]) { _, new in new }

    static func fields(version: Int) -> [String: Set<String>] { version >= 2 ? fields : fieldsV1 }

    static let referenceURL = "https://github.com/droidsam1/overreach/blob/main/docs/ai-exchange.md"
    static let schemaURL = "https://github.com/droidsam1/overreach/blob/main/docs/schemas/"
        + "overreach.plan.v2.schema.json"
}

extension PlanMessage {
    /// What the user pastes into the chat when they want routines, settings, blocks or runs back: the schema, an
    /// example and the rules. Shown before it is copied; the user decides when to send it.
    public static let formatGuide = """
        When I ask you to create or change routines, exercise settings, training blocks, my goal or planned runs \
        for my Overreach app, reply with one JSON code block that validates against this JSON Schema \
        (overreach.plan v2). Use only the fields in the schema: anything else is ignored. Reference: \(referenceURL)

        ```json
        \(jsonSchema)
        ```

        Example: a hybrid plan with 3 strength sessions a week and up to 2 runs towards a pain-free 5 km.

        ```json
        {
          "format": "overreach.plan",
          "version": 2,
          "mode": "replace",
          "goal": {
            "kind": "hybrid",
            "priority": "strength",
            "running": { "distanceMeters": 5000, "aimsForPainFree": true }
          },
          "routines": [
            {
              "id": "upper-a",
              "name": "Upper A",
              "focus": "strength",
              "exercises": ["Bench Press (Barbell)", "Bent Over Row (Barbell)"],
              "prescriptions": [
                {
                  "exercise": "Bench Press (Barbell)",
                  "scheme": { "type": "rpeBased", "sets": 5, "reps": 3, "targetRPE": 8 }
                }
              ]
            }
          ],
          "exerciseSettings": [
            {
              "exercise": "Bench Press (Barbell)",
              "focus": "strength",
              "scheme": { "type": "rpeBased", "sets": 4, "reps": 4, "targetRPE": 8 },
              "incrementKg": 2.5,
              "isMainLift": true
            }
          ],
          "startDate": "2027-01-04",
          "blocks": [
            { "name": "Strength", "focus": "strength", "weeks": 6, "routines": ["upper-a"], "sessionsPerWeek": 3 }
          ],
          "runs": [
            { "id": "w1-easy", "week": 1, "weekday": "wednesday", "purpose": "easy", "durationMinutes": 20,
              "prescription": { "intensityBasis": "perceivedEffort", "intensityTarget": 3 } },
            { "id": "w1-long", "week": 1, "weekday": "saturday", "purpose": "long", "distanceMeters": 3000 }
          ]
        }
        ```

        Rules:
        - Use exercise names exactly as in the "catalog" of my Overreach context.
        - "id" identifies a routine, a block or a run. Keep it when you revise it, so importing again updates it. \
        Ids from my context ("routines[].id", "declaredBlocks[].id", "runningSchedule[].id") update those.
        - Sets and reps per exercise go in "exerciseSettings". Use a routine's "prescriptions" only when that \
        routine needs different sets and reps (e.g. a strength block).
        - For a multi-week plan, list "blocks" in order; each one rotates through its routines.
        - Prescribe effort (targetRPE), not fixed loads: the app sets each load from my recent sessions.
        - If I give a session time limit, set "maxDurationMinutes" on each affected routine.
        - Use "restSeconds" in a routine prescription when it needs a specific rest interval.
        - If I ask for a deload, use a separate block with "isDeload": true and reduce weekly sets or effort.
        - Runs need a hybrid goal ("goal.kind": "hybrid", now or already in my context). Place each run with \
        "week" and "weekday" (week 1 is the 7 days from the first block's start, or "startDate") or with "day". \
        Run distances and durations are the whole session, walk breaks included. Grow one demand at a time and \
        keep each run within 10% of the longest recent run.
        - "mode": "replace" (default) replaces my planned blocks and runs from the plan's start. To add to my \
        current plan without rewriting it, use "mode": "extend": blocks with a known id are updated, new blocks \
        start after my last one, runs are added or updated by id, and { "id": "...", "remove": true } removes a run.
        - Plan the intent and the load. The app schedules around my recovery, pain and completed training.
        - Leave out anything that should not change.
        - If I send you a correction from Overreach, fix every point and send the whole JSON again.
        """
}
