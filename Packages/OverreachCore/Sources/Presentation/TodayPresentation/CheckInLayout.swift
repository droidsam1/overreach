import Domain
import Foundation
import PresentationKit

/// One answer of a symbol-and-word scale: the value stored in the check-in, an SF Symbol and the word.
public struct ScaleOption: Identifiable, Hashable, Sendable {
    public let value: Int
    public let symbolName: String
    public let name: String
    public var id: Int { value }

    public init(value: Int, symbolName: String, name: String) {
        self.value = value
        self.symbolName = symbolName
        self.name = name
    }
}

/// The blocks of the check-in sheet, in the order they appear.
public enum CheckInSection: Hashable, Sendable {
    case context, deviation, legResponse, energy, soreness, pain, details, anythingElse
}

/// The pushed screens of the guided pain flow (ADR-0051), one question group per screen.
public enum PainStep: Hashable, Sendable {
    /// Area and side.
    case area
    /// Type of pain, extent and onset.
    case kind
    /// Severity, the follow-up questions and, when they matter, the red flags.
    case severity
}

extension CheckInModel {
    // MARK: - Which questions show

    /// The blocks to render. The questions that change today's recommendation come first, then energy and
    /// soreness, pain, the collapsed details and "Anything else?" at the end.
    public var visibleSections: [CheckInSection] {
        var sections: [CheckInSection] = []
        if contextQuestionTitle != nil { sections.append(.context) }
        if deviationQuestionTitle != nil { sections.append(.deviation) }
        if legResponseQuestionTitle != nil { sections.append(.legResponse) }
        sections += [.energy, .soreness, .pain, .details, .anythingElse]
        return sections
    }

    /// "More details" (stress, sleep quality, note) opens by default when a deviation question is showing, because
    /// sleep and stress can explain it, or when any of them is already filled.
    public var detailsExpandedByDefault: Bool {
        deviationQuestionTitle != nil || stress != nil || sleepQuality != nil
            || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// "Anything else?" (sick, warning signs) opens by default only when one of them is already on.
    public var anythingElseExpandedByDefault: Bool { isSick || hasExerciseWarningSigns }

    public var moreDetailsTitle: String { L10n.text("More details") }
    public var anythingElseTitle: String { L10n.text("Anything else?") }

    /// Tapping the answer already chosen clears it, so every scale stays optional.
    public static func toggled(_ current: Int?, _ value: Int) -> Int? { current == value ? nil : value }

    // MARK: - Scales (one symbol per answer, shared by the Today card and the sheet)

    static func scale(_ options: [Option<Int>], symbols: [Int: String], fallback: String) -> [ScaleOption] {
        options.map { ScaleOption(value: $0.value, symbolName: symbols[$0.value] ?? fallback, name: $0.name) }
    }

    /// A battery family, not weather: the feeling scale is about charge.
    public var energyScaleOptions: [ScaleOption] { Self.symbolEnergyScale }

    static var symbolEnergyScale: [ScaleOption] {
        scale(
            energyScale,
            symbols: [
                1: "battery.0percent", 2: "battery.25percent", 3: "battery.50percent", 4: "battery.75percent",
                5: "battery.100percent",
            ],
            fallback: "battery.50percent"
        )
    }

    public var sorenessScale: [ScaleOption] {
        Self.scale(
            sorenessOptions,
            symbols: [0: "figure.walk", 1: "figure.cooldown", 2: "bandage", 3: "bandage.fill"], fallback: "bandage"
        )
    }

    public var stressScale: [ScaleOption] {
        Self.scale(
            stressOptions,
            symbols: [1: "leaf", 2: "wind", 3: "waveform.path", 4: "bolt", 5: "bolt.fill"], fallback: "waveform.path"
        )
    }

    public var sleepQualityScale: [ScaleOption] {
        Self.scale(
            sleepQualityOptions,
            symbols: [1: "moon.zzz", 2: "moon", 3: "minus.circle", 4: "moon.stars", 5: "moon.stars.fill"],
            fallback: "moon"
        )
    }

    // MARK: - Guided pain flow

    public var painYesNoTitle: String { L10n.text("Do you have pain?") }

    /// "Knee, Left" once an area is chosen; the row that reopens the flow.
    public var painSummary: String? {
        guard let zone = pain.zone else { return nil }
        let side = painSideOptions.first { $0.value == pain.side }?.name
        return [zone.displayName, side].compactMap { $0 }.joined(separator: ", ")
    }

    /// The screens of the flow for the answers so far: the third only exists when the pain needs follow-up
    /// questions (a focal spot, or a sharp, tingling or swollen feeling), as before.
    public var painSteps: [PainStep] {
        asksPainFollowUp ? [.area, .kind, .severity] : [.area, .kind]
    }

    public func painStepProgress(_ step: PainStep) -> String {
        let steps = painSteps
        let number = (steps.firstIndex(of: step) ?? 0) + 1
        return L10n.format("Step {1} of {2}", String(number), String(steps.count))
    }

    public func painStepTitle(_ step: PainStep) -> String {
        switch step {
        case .area: painZoneTitle
        case .kind: painQualityTitle
        case .severity: L10n.text("How strong is it?")
        }
    }

    /// Next is disabled until the step's required answer is given.
    public func canAdvance(from step: PainStep) -> Bool {
        switch step {
        case .area: pain.zone != nil
        case .kind: pain.quality != nil || pain.extent != nil
        case .severity: pain.severityDuringActivity != nil
        }
    }

    /// The screen after `step`, or `nil` when the flow is over.
    public func painStep(after step: PainStep) -> PainStep? {
        let steps = painSteps
        guard let index = steps.firstIndex(of: step), index + 1 < steps.count else { return nil }
        return steps[index + 1]
    }

    public func painNextTitle(from step: PainStep) -> String {
        painStep(after: step) == nil ? L10n.text("Done") : L10n.text("Next")
    }

    /// Onset is asked on the type screen once the answers need follow-up, as before.
    public var asksPainOnset: Bool { asksPainFollowUp }

    /// Red flags matter when the pain is strong (above the tolerated level of the run pain rules), began
    /// suddenly during a session, or one is already marked. Hidden otherwise to keep the flow short.
    public var showsRedFlags: Bool {
        guard reportsLocalizedPain, pain.zone != nil else { return false }
        if !pain.redFlagSet.isEmpty || pain.onset == .suddenDuringSession { return true }
        return (pain.severityDuringActivity ?? 0) > RunPainReport.defaultToleratedSeverity
    }

    /// Severity as five bands over the 0 to 10 scale; a band stores its representative value.
    public var painSeverityScale: [ScaleOption] {
        [
            ScaleOption(value: 0, symbolName: "circle", name: L10n.text("None")),
            ScaleOption(value: 2, symbolName: "circle.lefthalf.filled", name: L10n.text("Mild")),
            ScaleOption(value: 5, symbolName: "circle.inset.filled", name: L10n.text("Moderate")),
            ScaleOption(value: 7, symbolName: "circle.fill", name: L10n.text("Strong")),
            ScaleOption(value: 9, symbolName: "exclamationmark.circle.fill", name: L10n.text("Severe")),
        ]
    }

    /// The band holding the stored 0 to 10 value (0–1, 2–3, 4–5, 6–7, 8–10); `nil` while unanswered.
    public var painSeverityBand: Int? {
        guard let value = pain.severityDuringActivity else { return nil }
        switch value {
        case ...1: return 0
        case 2...3: return 2
        case 4...5: return 5
        case 6...7: return 7
        default: return 9
        }
    }

    /// Picks a band (the same band again clears the answer).
    public func setPainSeverityBand(_ band: Int) {
        pain.severityDuringActivity = Self.toggled(painSeverityBand, band)
    }
}
