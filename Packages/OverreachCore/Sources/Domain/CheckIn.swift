import Foundation

/// The user's daily subjective check-in (about 10 seconds to fill in).
public struct CheckIn: Hashable, Codable, Sendable {
    public struct Context: Hashable, Codable, Sendable {
        public enum Answer: String, Codable, Sendable { case yes, no, unsure, skipped }

        public let question: Question
        public let answer: Answer

        public init(question: Question, answer: Answer) {
            self.question = question
            self.answer = answer
        }
    }

    public enum LegResponse: String, Codable, Sendable {
        case normal, heavy, limited, notWarmedUp, skipped
    }

    public var day: CalendarDay
    public var isSick: Bool
    /// 1 (exhausted) … 5 (great).
    public var energy: Int?
    /// 0 (none) … 3 (very sore).
    public var soreness: Int?
    public var note: String?
    public var context: Context?
    public var legResponse: LegResponse?
    /// The athlete reports a symptom such as chest discomfort, unusual breathlessness or dizziness.
    public var exerciseWarningSigns: Bool?
    /// One area of localized pain or soreness (ADR-0051). Carries no weight in the readiness light.
    public var localizedPain: LocalizedPain?
    /// Stress or tension today, 1 (calm) … 5 (very tense). Optional; zero weight in the readiness light
    /// (ADR-0049). Older backups have no value.
    public var stress: Int?
    /// How well the athlete slept, 1 (poor) … 5 (very good). Optional context beside the measured hours.
    public var sleepQuality: Int?
    /// What the athlete thinks explains an HRV or resting HR deviation today. Optional and never inferred.
    public var deviationCause: DeviationCause?

    public init(
        day: CalendarDay, isSick: Bool = false, energy: Int? = nil, soreness: Int? = nil, note: String? = nil,
        context: Context? = nil, exerciseWarningSigns: Bool? = nil, legResponse: LegResponse? = nil,
        localizedPain: LocalizedPain? = nil, stress: Int? = nil, sleepQuality: Int? = nil,
        deviationCause: DeviationCause? = nil
    ) {
        self.day = day
        self.isSick = isSick
        self.energy = energy
        self.soreness = soreness
        self.note = note
        self.context = context
        self.legResponse = legResponse
        self.exerciseWarningSigns = exerciseWarningSigns
        self.localizedPain = localizedPain
        self.stress = stress
        self.sleepQuality = sleepQuality
        self.deviationCause = deviationCause
    }

    /// Stress at or above this on the 1–5 scale counts as "more stressed than usual" (ADR-0049).
    public static let highStress = 4
}

extension CheckIn {
    /// A cause the athlete names for a deviating HRV or resting HR (ADR-0049). `none` is an answer: nothing
    /// explains it.
    public enum DeviationCause: String, Codable, Sendable, CaseIterable {
        case alcohol, lateMeal, heat, travel, poorNight, none

        /// A named cause explains the deviation; `none` does not.
        public var isExplanation: Bool { self != .none }
    }

    /// The day's life-stress answer, from the 1–5 scale when given, else the yes/no question.
    /// `nil` for "not sure", "skip" or no answer.
    public var reportsLifeStress: Bool? {
        if let stress { return stress >= Self.highStress }
        guard context?.question == .stress else { return nil }
        switch context?.answer {
        case .yes: return true
        case .no: return false
        default: return nil
        }
    }
}

extension CheckIn.Context {
    public enum Question: String, Codable, Sendable { case symptoms, stress, fatigue, runningPain }
}
