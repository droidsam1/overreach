import Domain
import Foundation
import Observation
import PresentationKit

/// The daily check-in sheet (about 10 seconds): sick, energy, soreness and a note. It feeds the readiness light
/// (`readiness-subjective`, `illness-return` in `docs/evidence.md`). Opened from Today, which reloads after saving.
@MainActor
@Observable
public final class CheckInModel: Identifiable {
    public var isSick: Bool
    public var hasExerciseWarningSigns: Bool
    /// 1 (exhausted) … 5 (great); `nil` = not answered.
    public var energy: Int?
    /// 0 (none) … 3 (very sore); `nil` = not answered.
    public var soreness: Int?
    public var note: String
    public var contextAnswer: CheckIn.Context.Answer?
    public var legResponse: CheckIn.LegResponse?
    /// Stress or tension today, 1 (calm) … 5 (very tense); `nil` = not answered. Zero weight in the light.
    public var stress: Int?
    /// 1 (poor) … 5 (very good); `nil` = not answered.
    public var sleepQuality: Int?
    /// What may explain a deviating HRV or resting HR; `nil` = not answered.
    public var deviationCause: CheckIn.DeviationCause?
    public private(set) var isSaving = false
    public private(set) var errorMessage: String?

    public let day: CalendarDay
    private let original: CheckIn?
    private let contextQuestion: CheckIn.Context.Question?
    private let asksAboutLegResponse: Bool
    private let asksAboutDeviation: Bool
    private let checkIns: any CheckInRepository
    private let backup: (any BackupService)?
    private let clock: @Sendable () -> Date

    public init(
        day: CalendarDay, existing: CheckIn?, checkIns: any CheckInRepository, backup: (any BackupService)? = nil,
        contextQuestion: CheckIn.Context.Question? = nil, asksAboutLegResponse: Bool = false,
        asksAboutDeviation: Bool = false, clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.day = day
        self.original = existing
        self.contextQuestion = existing?.context?.question ?? contextQuestion
        self.contextAnswer = existing?.context?.answer
        self.asksAboutLegResponse = asksAboutLegResponse || existing?.legResponse != nil
        self.legResponse = existing?.legResponse
        self.asksAboutDeviation = asksAboutDeviation || existing?.deviationCause != nil
        self.deviationCause = existing?.deviationCause
        self.stress = existing?.stress
        self.sleepQuality = existing?.sleepQuality
        self.isSick = existing?.isSick ?? false
        self.hasExerciseWarningSigns = existing?.exerciseWarningSigns ?? false
        self.energy = existing?.energy
        self.soreness = existing?.soreness
        self.note = existing?.note ?? ""
        self.checkIns = checkIns
        self.backup = backup
        self.clock = clock
    }

    public var contextQuestionTitle: String? { Self.title(for: contextQuestion) }

    static func title(for question: CheckIn.Context.Question?) -> String? {
        switch question {
        case .symptoms: L10n.text("Do new symptoms make you feel too unwell to train today?")
        case .stress: L10n.text("Have you felt more stressed than usual lately?")
        case .fatigue: L10n.text("Do you feel more fatigued than usual today?")
        case .runningPain: L10n.text("Did the pain get worse or change your stride on your last run?")
        case nil: nil
        }
    }

    public var contextOptions: [Option<CheckIn.Context.Answer>] {
        [
            Option(value: .yes, name: L10n.text("Yes")),
            Option(value: .no, name: contextQuestion == .symptoms
                ? L10n.text("No symptoms affecting training") : L10n.text("No")),
            Option(value: .unsure, name: L10n.text("Not sure")),
            Option(value: .skipped, name: L10n.text("Skip for today")),
        ]
    }

    static var warmupQuestion: String { L10n.text("How do your legs feel during the warm-up?") }

    public var legResponseQuestionTitle: String? {
        asksAboutLegResponse ? Self.warmupQuestion : nil
    }

    public var legResponseOptions: [Option<CheckIn.LegResponse>] {
        [
            Option(value: .normal, name: L10n.text("As usual")),
            Option(value: .heavy, name: L10n.text("Heavy, but I can move normally")),
            Option(value: .limited, name: L10n.text("My movement is limited")),
            Option(value: .notWarmedUp, name: L10n.text("I haven't warmed up yet")),
            Option(value: .skipped, name: L10n.text("Skip for today")),
        ]
    }

    public var deviationQuestionTitle: String? {
        asksAboutDeviation ? L10n.text("Your HRV or resting HR is off your usual range. What may explain it?") : nil
    }

    public var deviationOptions: [Option<CheckIn.DeviationCause>] {
        [
            Option(value: .alcohol, name: L10n.text("Alcohol last night")),
            Option(value: .lateMeal, name: L10n.text("Late or heavy meal")),
            Option(value: .heat, name: L10n.text("Heat")),
            Option(value: .travel, name: L10n.text("Travel")),
            Option(value: .poorNight, name: L10n.text("Poor night")),
            Option(value: .none, name: L10n.text("None of these")),
        ]
    }

    public static var stressTitle: String { L10n.text("How tense or stressed do you feel today?") }
    public static var sleepQualityTitle: String { L10n.text("How well did you sleep?") }

    public var stressOptions: [Option<Int>] {
        [
            Option(value: 1, name: L10n.text("Calm")),
            Option(value: 2, name: L10n.text("Slight")),
            Option(value: 3, name: L10n.text("Moderate")),
            Option(value: 4, name: L10n.text("High")),
            Option(value: 5, name: L10n.text("Very high")),
        ]
    }

    public var sleepQualityOptions: [Option<Int>] {
        [
            Option(value: 1, name: L10n.text("Very poor")),
            Option(value: 2, name: L10n.text("Poor")),
            Option(value: 3, name: L10n.text("OK")),
            Option(value: 4, name: L10n.text("Good")),
            Option(value: 5, name: L10n.text("Very good")),
        ]
    }

    public var energyOptions: [Option<Int>] { Self.energyScale }

    /// The feeling scale, 1 (exhausted) … 5 (great); shared with the one-tap prompt on Today.
    static var energyScale: [Option<Int>] {
        [
            Option(value: 1, name: L10n.text("Exhausted")),
            Option(value: 2, name: L10n.text("Tired")),
            Option(value: 3, name: L10n.text("So-so")),
            Option(value: 4, name: L10n.text("Good")),
            Option(value: 5, name: L10n.text("Great")),
        ]
    }

    public var sorenessOptions: [Option<Int>] {
        [
            Option(value: 0, name: L10n.text("Not sore")),
            Option(value: 1, name: L10n.text("Mild")),
            Option(value: 2, name: L10n.text("Sore")),
            Option(value: 3, name: L10n.text("Very sore")),
        ]
    }

    /// The check-in as it would be saved.
    public var draft: CheckIn {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let context = contextQuestion.flatMap { question in
            contextAnswer.map { CheckIn.Context(question: question, answer: $0) }
        }
        let warningSigns: Bool? = if hasExerciseWarningSigns || original?.exerciseWarningSigns != nil {
            hasExerciseWarningSigns
        } else {
            nil
        }
        return CheckIn(
            day: day, isSick: isSick, energy: energy, soreness: soreness, note: trimmed.isEmpty ? nil : trimmed,
            context: context, exerciseWarningSigns: warningSigns, legResponse: legResponse,
            stress: stress, sleepQuality: sleepQuality, deviationCause: deviationCause
        )
    }

    /// Something to save: a changed check-in, or a first one with at least one answer.
    public var canSave: Bool {
        guard !isSaving else { return false }
        if let original { return draft != original }
        return isSick || hasExerciseWarningSigns || energy != nil || soreness != nil
            || draft.note != nil || draft.context != nil || legResponse != nil
            || stress != nil || sleepQuality != nil || deviationCause != nil
    }

    /// Saves and returns `true`; on failure keeps the sheet open with `errorMessage`.
    public func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await checkIns.save(draft)
            errorMessage = nil
            await backup?.backUpIfConfigured(now: clock())
            return true
        } catch {
            errorMessage = L10n.text("Could not save your check-in.")
            return false
        }
    }
}
