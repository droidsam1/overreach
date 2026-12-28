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
    /// The answers of the localized pain block. Only saved while `reportsLocalizedPain` is on and a zone is chosen.
    public var pain: LocalizedPain
    /// What the athlete chose for the pain toggle; `nil` until touched, so soreness can suggest it (ADR-0051).
    private var painToggle: Bool?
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
        self.pain = existing?.localizedPain ?? LocalizedPain()
        self.painToggle = existing?.localizedPain == nil ? nil : true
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
        asksAboutLegResponse && !hasExerciseWarningSigns && !isSick ? Self.warmupQuestion : nil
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

    // MARK: - Localized pain (ADR-0051)

    /// On when the athlete turned it on, or soreness of 2 or more suggests it and they did not turn it off.
    public var reportsLocalizedPain: Bool {
        get { painToggle ?? ((soreness ?? 0) >= 2) }
        set {
            painToggle = newValue
            if !newValue { pain = LocalizedPain() }
        }
    }

    /// The follow-up questions: only for a specific spot, or a sharp, tingling or swollen feeling.
    public var asksPainFollowUp: Bool { reportsLocalizedPain && pain.zone != nil && pain.needsFollowUp }

    public var redFlagOptions: [Option<LocalizedPain.RedFlag>] {
        LocalizedPain.RedFlag.allCases.map { Option(value: $0, name: $0.displayName) }
    }

    public func isRedFlagOn(_ flag: LocalizedPain.RedFlag) -> Bool { pain.redFlagSet.contains(flag) }

    public func setRedFlag(_ flag: LocalizedPain.RedFlag, isOn: Bool) {
        if isOn { pain.redFlagSet.insert(flag) } else { pain.redFlagSet.remove(flag) }
    }

    public var painToggleTitle: String { L10n.text("Pain in one specific area?") }
    public var painZoneTitle: String { L10n.text("Where is it?") }
    public var painSideTitle: String { L10n.text("Which side?") }
    public var painExtentTitle: String { L10n.text("Is it spread out or in one spot?") }
    public var painQualityTitle: String { L10n.text("What does it feel like?") }
    public var painSeverityTitle: String { L10n.text("Pain during activity, 0 to 10") }
    public var painSettledTitle: String { L10n.text("Did it settle overnight?") }
    public var painStiffnessTitle: String { L10n.text("Stiff for over 30 minutes after waking?") }
    public var painLimitsTitle: String { L10n.text("Does it limit your movement?") }
    public var painWorseTitle: String { L10n.text("Worse than yesterday?") }
    public var painOnsetTitle: String { L10n.text("How did it start?") }
    public var redFlagsTitle: String { L10n.text("Any of these?") }

    public var painZoneOptions: [Option<LocalizedPain.Zone>] {
        LocalizedPain.Zone.allCases.map { Option(value: $0, name: $0.displayName) }
    }

    public var painSideOptions: [Option<LocalizedPain.Side>] {
        [
            Option(value: .left, name: L10n.text("Left")),
            Option(value: .right, name: L10n.text("Right")),
            Option(value: .both, name: L10n.text("Both")),
        ]
    }

    public var painExtentOptions: [Option<LocalizedPain.Extent>] {
        [
            Option(value: .diffuse, name: L10n.text("Spread through the muscle")),
            Option(value: .focal, name: L10n.text("One specific spot")),
        ]
    }

    public var painQualityOptions: [Option<LocalizedPain.Quality>] {
        [
            Option(value: .dullAche, name: L10n.text("Dull ache, like soreness")),
            Option(value: .sharp, name: L10n.text("Sharp or stabbing")),
            Option(value: .tinglingOrNumb, name: L10n.text("Tingling or numb")),
            Option(value: .swollen, name: L10n.text("Swollen")),
        ]
    }

    public var painOnsetOptions: [Option<LocalizedPain.Onset>] {
        [
            Option(value: .suddenDuringSession, name: L10n.text("Suddenly during a session")),
            Option(value: .gradual, name: L10n.text("Gradually")),
        ]
    }

    public var painSeverityOptions: [Option<Int>] {
        LocalizedPain.severityScale.map { Option(value: $0, name: String($0)) }
    }

    public var painYesNoOptions: [Option<Bool>] {
        [Option(value: true, name: L10n.text("Yes")), Option(value: false, name: L10n.text("No"))]
    }

    /// The pain block as it would be saved: needs a zone, and drops follow-up answers the questions did not ask.
    private var draftPain: LocalizedPain? {
        guard reportsLocalizedPain, pain.zone != nil else { return nil }
        guard !pain.needsFollowUp else { return pain }
        return LocalizedPain(
            zone: pain.zone, side: pain.side, extent: pain.extent, quality: pain.quality, redFlags: pain.redFlagSet
        )
    }

    public var deviationQuestionTitle: String? {
        asksAboutDeviation ? Self.deviationQuestion : nil
    }

    static var deviationQuestion: String {
        L10n.text("Your HRV or resting HR is off your usual range. What may explain it?")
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
            localizedPain: draftPain, stress: stress, sleepQuality: sleepQuality, deviationCause: deviationCause
        )
    }

    /// Something to save: a changed check-in, or a first one with at least one answer.
    public var canSave: Bool {
        guard !isSaving else { return false }
        if let original { return draft != original }
        return isSick || hasExerciseWarningSigns || energy != nil || soreness != nil
            || draft.note != nil || draft.context != nil || legResponse != nil || draft.localizedPain != nil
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
