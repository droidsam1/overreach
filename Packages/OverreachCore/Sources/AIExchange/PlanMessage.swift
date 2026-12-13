import Foundation

/// Routines, exercise settings, blocks, a hybrid goal and planned runs proposed by an AI assistant (ADR-0017,
/// ADR-0054): `overreach.plan`, with its field reference in `docs/ai-exchange.md`.
/// `jsonSchema` describes the current v2 revision. Version 1 messages remain readable.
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
        public var continuous: Bool?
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
        /// `false`: optional, never missed and never rescheduled. Absent: required.
        public var required: Bool?
    }

    /// The structure of a run: intervals, warm-up and cool-down. Run/walk is intervals with walking recovery.
    public struct RunPrescriptionProposal: Codable, Hashable, Sendable {
        public var repetitions: Int?
        public var recoverySeconds: Int?
        public var intensityBasis: String?
        public var intensityTarget: Int?
        public var warmUpMinutes: Int?
        public var coolDownMinutes: Int?
        public var workSeconds: Int?
        public var workMeters: Int?
        public var recoveryMeters: Int?
        /// `walk`, `jog` or `stand`.
        public var recovery: String?
    }

    /// A run every week of a block, without a date: the app picks the day.
    public struct RunSessionProposal: Codable, Hashable, Sendable {
        public var id: String?
        public var purpose: String?
        public var durationMinutes: Int?
        public var distanceMeters: Int?
        public var prescription: RunPrescriptionProposal?
        public var required: Bool?
        /// Weekdays to try first, in order.
        public var preferredDays: [String]?
        /// Never the day after a dated lower-body strength session.
        public var avoidDayAfterLowerBody: Bool?
    }

    /// How one week of a block differs from the others.
    public struct WeekAdjustmentProposal: Codable, Hashable, Sendable {
        public var week: Int?
        public var setsMultiplier: Double?
        public var rpeOffset: Double?
        public var runDoseMultiplier: Double?
        public var routineVariants: [RoutineVariantProposal]?
    }

    public struct RoutineVariantProposal: Codable, Hashable, Sendable {
        public var routine: String?
        public var reason: String?
        public var exercises: [ExerciseOverrideProposal]?
    }

    public struct ExerciseOverrideProposal: Codable, Hashable, Sendable {
        public var exercise: String?
        public var workingSets: Int?
        public var reps: Int?
        public var targetRPE: Double?
        public var omitted: Bool?
    }

    /// Timed sets for a hold, e.g. 3 × 30 s of a plank.
    public struct HoldProposal: Codable, Hashable, Sendable {
        public var sets: Int?
        public var seconds: Int?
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
        /// v2: `strength` (default), `skill` or `mobility`.
        public var kind: String?
        /// v2 optional measurable goal for a skill routine.
        public var skillGoal: SkillGoalProposal?
    }

    public struct SkillGoalProposal: Codable, Hashable, Sendable {
        public var measure: String?
        public var exercise: String?
        public var levels: [String]?
        public var target: Int?
    }

    /// A scheme for one exercise of one routine. It wins over the exercise's own settings in that routine.
    public struct PrescriptionProposal: Codable, Hashable, Sendable {
        public var exercise: String?
        public var scheme: SchemeProposal?
        public var restSeconds: Int?
        /// v2: timed sets for a hold exercise, instead of a scheme.
        public var hold: HoldProposal?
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
        /// v2: fewest and most strength sessions a week; `sessionsPerWeek` is the target.
        public var minSessionsPerWeek: Int?
        public var maxSessionsPerWeek: Int?
        /// v2: routines offered as extras (skill, mobility), never counted as missed.
        public var optionalRoutines: [String]?
        /// v2: runs every week of the block, placed by the app.
        public var runSessions: [RunSessionProposal]?
        /// v2: weeks with other sets, efforts or run doses.
        public var weekAdjustments: [WeekAdjustmentProposal]?
        public var strengthWindows: [StrengthWindow]?
    }

    /// The shared wire shape for imports and exported block revisions.
    public struct StrengthWindow: Codable, Hashable, Sendable {
        public let routine: String
        public let occurrence: Int
        public let week: Int?
        public let startDay: Int
        public let endDay: Int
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
        "routine": fieldsV1["routine", default: []].union(["kind", "skillGoal"]),
        "skillGoal": ["measure", "exercise", "levels", "target"],
        "prescription": fieldsV1["prescription", default: []].union(["hold"]),
        "hold": ["sets", "seconds"],
        "block": fieldsV1["block", default: []].union([
            "id", "minSessionsPerWeek", "maxSessionsPerWeek", "optionalRoutines", "runSessions", "weekAdjustments",
            "strengthWindows",
        ]),
        "runSession": ["id", "purpose", "durationMinutes", "distanceMeters", "prescription", "required",
                       "preferredDays", "avoidDayAfterLowerBody"],
        "strengthWindow": ["routine", "occurrence", "week", "startDay", "endDay"],
        "weekAdjustment": ["week", "setsMultiplier", "rpeOffset", "runDoseMultiplier", "routineVariants"],
        "routineVariant": ["routine", "reason", "exercises"],
        "exerciseOverride": ["exercise", "workingSets", "reps", "targetRPE", "omitted"],
        "goal": ["kind", "priority", "targetDate", "priorityLifts", "running"],
        "runningGoal": ["distanceMeters", "targetSeconds", "aimsForPainFree", "continuous"],
        "run": ["id", "day", "week", "weekday", "purpose", "durationMinutes", "distanceMeters", "prescription",
                "racePriority", "remove", "required"],
        "runPrescription": ["repetitions", "recoverySeconds", "intensityBasis", "intensityTarget", "warmUpMinutes",
                            "coolDownMinutes", "workSeconds", "workMeters", "recoveryMeters", "recovery"],
    ]) { _, new in new }

    static func fields(version: Int) -> [String: Set<String>] { version >= 2 ? fields : fieldsV1 }

    static let referenceURL = "https://github.com/droidsam1/overreach/blob/main/docs/ai-exchange.md"
    static let validationGuideURL = "https://github.com/droidsam1/overreach/blob/main/docs/coaching-cli.md"
        + "#package-a-standalone-plan"
    // Published revisions are frozen. Add a new path when the bundled contract changes.
    static let schemaURL = "https://raw.githubusercontent.com/droidsam1/overreach/main/docs/schemas/"
        + "v2-routine-variants/overreach.plan.v2.schema.json"
}

extension PlanMessage {
    /// What the user pastes into the chat when they want routines, settings, blocks or runs back: the schema, an
    /// example and the rules. Shown before it is copied; the user decides when to send it.
    public static let formatGuide = """
        When I ask you to create or change routines, exercise settings, training blocks, my goal or planned runs \
        for my Overreach app, reply with one JSON code block that validates against this JSON Schema \
        (overreach.plan v2). Use only the fields in this installation's schema. Download: \(schemaURL)
        Reference: \(referenceURL)
        If you create a file for Overreach, save this exact JSON as `overreach-plan.overreach` (UTF-8 JSON, no wrapper).
        Use JSON only: no comments, Markdown fences or trailing commas. If you cannot run a validator, check that each
        routine has a name and exercise, IDs are unique, block routine references resolve, prescriptions belong to
        their routines, and values use the schema's types and ranges. Do not claim automated validation ran.

        ```json
        \(jsonSchema)
        ```

        Example: a hybrid plan with 2 to 3 strength sessions a week, a weekly run/walk session, an optional easy \
        run and a lighter fourth week, towards a pain-free 5 km.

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
            },
            {
              "id": "core",
              "name": "Core",
              "kind": "mobility",
              "exercises": ["Plank"],
              "prescriptions": [{ "exercise": "Plank", "hold": { "sets": 3, "seconds": 30 } }]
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
            {
              "id": "base",
              "name": "Strength",
              "focus": "strength",
              "weeks": 4,
              "routines": ["upper-a"],
              "minSessionsPerWeek": 2,
              "sessionsPerWeek": 3,
              "maxSessionsPerWeek": 3,
              "optionalRoutines": ["core"],
              "strengthWindows": [{ "routine": "upper-a", "occurrence": 2, "startDay": 3, "endDay": 5 }],
              "runSessions": [
                {
                  "id": "run-walk",
                  "purpose": "easy",
                  "durationMinutes": 28,
                  "preferredDays": ["tuesday", "thursday"],
                  "avoidDayAfterLowerBody": true,
                  "prescription": {
                    "warmUpMinutes": 5, "repetitions": 6, "workSeconds": 120, "recoverySeconds": 60,
                    "recovery": "walk", "coolDownMinutes": 5
                  }
                },
                { "id": "extra", "purpose": "easy", "durationMinutes": 20, "required": false }
              ],
              "weekAdjustments": [{ "week": 4, "setsMultiplier": 0.6, "rpeOffset": -1, "runDoseMultiplier": 0.8 }]
            }
          ],
          "runs": [
            { "id": "w1-long", "week": 1, "weekday": "saturday", "purpose": "long", "distanceMeters": 3000 }
          ]
        }
        ```

        Rules:
        - Use exercise names exactly as in the "catalog" of my Overreach context.
        - "id" identifies a routine, a block or a run. Keep it when you revise it, so importing again updates it. \
        Ids from my context ("routines[].id", "declaredBlocks[].id", "runningSchedule[].id") update those.
        - Sets and reps per exercise go in "exerciseSettings". Use a routine's "prescriptions" only when that \
        routine needs different sets and reps (e.g. a strength block). For a hold exercise, give "hold" \
        (sets and seconds) instead of a scheme.
        - For a multi-week plan, list "blocks" in order; each one rotates through its routines. \
        "sessionsPerWeek" is the target; "minSessionsPerWeek" and "maxSessionsPerWeek" give the range, and \
        only the minimum counts as missed. "sessionsPerWeek": 0 is a week or block without strength.
        - Use "strengthWindows" for eligible ranges within a seven-day block week. "routine" is a rotation \
        routine's id or name. "occurrence" is its 1-based session number within that week. "startDay" and \
        "endDay" are inclusive offsets from the week start (0–6, startDay ≤ endDay). Omit "week" to repeat, \
        or give a 1-based block week to override that occurrence there. I confirm exact dates in the app.
        - Prescribe effort (targetRPE), not fixed loads: the app sets each load from my recent sessions.
        - If I give a session time limit, set "maxDurationMinutes" on each affected routine.
        - Use "restSeconds" in a routine prescription when it needs a specific rest interval.
        - For a lighter or harder week inside a block, use "weekAdjustments" (setsMultiplier, rpeOffset, \
        runDoseMultiplier). For a separate deload, use a block with "isDeload": true and reduce weekly sets or \
        effort.
        - For a temporary named routine in a deload or return week, add "routineVariants" to that week's \
        adjustment: [{"routine":"lower-b","reason":"returnAfterDeload","exercises":[{"exercise":"Squat", \
        "workingSets":2,"reps":5,"targetRPE":6},{"exercise":"Calf Raise","omitted":true}]}]. Use catalog names \
        and a routine id or name in the block. Reasons: deload, returnAfterDeload, returnAfterBreak. Omitted targets \
        inherit the base routine; an omitted exercise has no other targets. Sets 1–20, reps 1–100, RPE 5–10. \
        Timed exercises accept only workingSets or omission. Keep at least one exercise; no duplicates. Variants \
        replace whole-week strength and reactive deload reductions once; day caps still apply. A return week \
        must be explicitly planned; do not infer a mandatory ramp after a vacation or lighter week.
        - Mobility, skill or technique routines ("kind") go in a block's "optionalRoutines"; optional runs have \
        "required": false. Optional work is never counted as missed and never rescheduled.
        - A skill routine can include "skillGoal": {"measure":"holdSeconds","exercise":"Handstand","target":30}, \
        {"measure":"reps","exercise":"Band Pull-up","target":8}, or \
        {"measure":"level","levels":["Incline Push-up","Knee Push-up","Push-up"],"target":3}. \
        The progression labels are heuristics based only on logged working sets, not skill quality.
        - Runs need a hybrid goal ("goal.kind": "hybrid", now or already in my context). For runs every week, \
        use a block's "runSessions" (the block needs an "id"): the app picks the days, trying "preferredDays" \
        first. Use dated "runs" for races, tests and fixed appointments, placed with "week" and "weekday" \
        (week 1 is the 7 days from the first block's start, or "startDate") or with "day".
        - Run distances and durations are the whole session, walk breaks included. Describe run/walk and \
        intervals in "prescription": warm-up, repetitions of work and recovery ("recovery": "walk" for run/walk) \
        and cool-down. Grow one demand at a time and keep each run within 10% of the longest recent run.
        - Set "goal.running.continuous": true only when I want to run the distance without walk breaks. \
        Towards it, start from my recent runs and prefer two runs a week. Do not promise a completion date or that \
        strength work prevents injury; hip and trunk exercises are optional extras. Do not plan around pain: when \
        it persists or has warning signs, tell me to see a clinician.
        - "mode": "replace" (default) replaces my planned blocks and runs from the plan's start. To add to my \
        current plan without rewriting it, use "mode": "extend": blocks with a known id are updated, new blocks \
        start after my last one, runs are added or updated by id, and { "id": "...", "remove": true } removes a run. \
        Anything you leave out in "extend" stays as it is.
        - A block you send replaces my block with that id entirely, its "runSessions" and \
        "strengthWindows" included: copy the entries \
        to keep from "declaredBlocks" in my context. Future runs of sessions or weeks you leave out are removed, \
        and Overreach lists them before I confirm. Completed runs and runs I moved or postponed always stay.
        - Plan the intent and the load. The app schedules around my recovery, pain and completed training.
        - Leave out anything that should not change.
        - If I send you a correction from Overreach, fix every point and send the whole JSON again.
        """
}
