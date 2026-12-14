import Analytics
import Domain
import Foundation
import PresentationKit

/// A choice for this lookup only. `skipped` and `notSelected` are distinct so the screen can honor either state.
public enum PowerliftingCategoryChoice: String, CaseIterable, Sendable {
    case notSelected, female, male, skipped

    public var title: String {
        switch self {
        case .notSelected: return L10n.text("Choose a category")
        case .female: return L10n.text("Female competition category")
        case .male: return L10n.text("Male competition category")
        case .skipped: return L10n.text("Skip this comparison")
        }
    }

    var sourceCategory: PowerliftingReference.Category? {
        switch self {
        case .female: return .female
        case .male: return .male
        case .notSelected, .skipped: return nil
        }
    }
}

public enum PowerliftingLiftChoice: String, CaseIterable, Sendable {
    case notSelected, squat, benchPress, deadlift

    public var title: String {
        switch self {
        case .notSelected: return L10n.text("Choose a competition lift")
        case .squat: return L10n.text("Squat")
        case .benchPress: return L10n.text("Bench press")
        case .deadlift: return L10n.text("Deadlift")
        }
    }

    var referenceLift: PowerliftingReference.Lift? {
        switch self {
        case .notSelected: return nil
        case .squat: return .squat
        case .benchPress: return .benchPress
        case .deadlift: return .deadlift
        }
    }
}

public struct PowerliftingReferenceSummary: Equatable, Sendable {
    public let result: String
    public let position: String
    public let range: String
    public let sample: String
    public let stratum: String
    public let p20Confidence: String
    public let p80Confidence: String
    public let sourceTitle: String
    public let sourceURL: String
    public let licenseTitle: String
    public let licenseURL: String
    public let population: String
    public let limitations: [String]
    public let nextStep: String
}

enum PowerliftingReferencePresentation {
    private struct BoundaryDisplay {
        let value: String
        let lower: String
        let upper: String
    }

    static func unavailable(_ reason: PowerliftingReference.UnavailableReason) -> String {
        switch reason {
        case .categoryNotSelected, .categoryDeclined: categoryReason(reason)
        case .ageMissing, .ageUnsupported, .meetYearUnsupported: dateReason(reason)
        case .exerciseUnsupported, .notSingle, .sourceCellMissing, .sourceBoundsInvalid: liftReason(reason)
        case .loadMissing, .loadInvalid, .bodyMassMissing, .bodyMassInvalid, .ratioInvalid, .meetNotConfirmed:
            measurementReason(reason)
        }
    }

    private static func categoryReason(_ reason: PowerliftingReference.UnavailableReason) -> String {
        switch reason {
        case .categoryNotSelected: L10n.text("Choose a source category for this comparison, or skip it.")
        case .categoryDeclined: L10n.text("Comparison is off because you skipped the source category.")
        default: L10n.text("Choose a source category for this comparison, or skip it.")
        }
    }

    private static func dateReason(_ reason: PowerliftingReference.UnavailableReason) -> String {
        switch reason {
        case .ageMissing: L10n.text("Enter age on the meet date.")
        case .ageUnsupported: L10n.text("This reference covers ages 18–79. Other ages are unavailable.")
        case .meetYearUnsupported: L10n.text("This reference covers meets from 1968 through 2022.")
        default: L10n.text("Enter age on the meet date.")
        }
    }

    private static func liftReason(_ reason: PowerliftingReference.UnavailableReason) -> String {
        switch reason {
        case .exerciseUnsupported:
            L10n.text("Only exact competition lifts are supported. Variations stay personal.")
        case .notSingle: L10n.text("Only a one-repetition meet result can be compared.")
        case .sourceCellMissing: L10n.text("No reference cell is available for this result.")
        case .sourceBoundsInvalid:
            L10n.text("This published source cell has invalid confidence interval bounds, so it is unavailable.")
        default: L10n.text("No reference cell is available for this result.")
        }
    }

    private static func measurementReason(_ reason: PowerliftingReference.UnavailableReason) -> String {
        switch reason {
        case .loadMissing: L10n.text("Choose a logged single with a recorded load.")
        case .loadInvalid: L10n.text("The meet result needs a positive load.")
        case .bodyMassMissing: L10n.text("Enter the body mass recorded at the same meet.")
        case .bodyMassInvalid: L10n.text("The same-meet body mass needs to be a positive value.")
        case .ratioInvalid: L10n.text("These values cannot form a finite lift-to-body-mass ratio.")
        case .meetNotConfirmed:
            L10n.text("Confirm the drug-tested unequipped category and the successful judged attempt.")
        default: L10n.text("Enter the body mass recorded at the same meet.")
        }
    }

    static var noLift: String {
        L10n.text("Choose the exact squat, bench press or deadlift. Variations are unavailable.")
    }

    static var missingYear: String { L10n.text("Enter the meet year.") }
    static var missingLoad: String { L10n.text("Enter the successful single load from that meet.") }
    static var invalidNumber: String { L10n.text("Enter a valid number using your locale's decimal separator.") }

    static func summary(
        _ comparison: PowerliftingReference.Comparison, format: Format
    ) -> PowerliftingReferenceSummary {
        let cell = comparison.cell
        let ratio = format.number(comparison.ratio, maxFractionDigits: 3)
        let lower = format.fixed(cell.p20.value, digits: 2)
        let upper = format.fixed(cell.p80.value, digits: 2)
        let sample = L10n.format("{1} meet entries", format.number(Double(cell.sampleCount), maxFractionDigits: 0))
        let stratum = L10n.format(
            "Age {1} · {2} · {3}", cell.ageBand.title, categoryTitle(cell.category), liftTitle(cell.lift)
        )
        let p20Values = boundaryValues(cell.p20, format: format)
        let p80Values = boundaryValues(cell.p80, format: format)
        let p20 = L10n.format(
            "P20 {1} · 95 percent confidence interval {2}–{3}", p20Values.value,
            p20Values.lower, p20Values.upper
        )
        let p80 = L10n.format(
            "P80 {1} · 95 percent confidence interval {2}–{3}", p80Values.value,
            p80Values.lower, p80Values.upper
        )
        return PowerliftingReferenceSummary(
            result: L10n.format("Your meet result: {1} × same-meet body mass", ratio),
            position: positionText(comparison.position),
            range: L10n.format("P20–P80 range: {1}–{2} × same-meet body mass", lower, upper),
            sample: sample,
            stratum: stratum,
            p20Confidence: p20,
            p80Confidence: p80,
            sourceTitle: PowerliftingReference.sourceTitle,
            sourceURL: "https://doi.org/10.1016/j.jsams.2024.07.005",
            licenseTitle: L10n.text("Creative Commons Attribution 4.0 (CC BY 4.0)"),
            licenseURL: "https://creativecommons.org/licenses/by/4.0/",
            population: L10n.text(
                "Drug-tested, unequipped powerlifting results (1968–2022), 15 federations, five world regions."
            ),
            limitations: [
                L10n.text("This is not a verified natural-athlete census or an average-gym sample."),
                L10n.text("Entries may include repeat competitors; rules and access vary."),
                L10n.text("Weight classes are pooled, and strength still varies by class."),
                L10n.text("This descriptive range gives no training target."),
            ],
            nextStep: L10n.text("Your personal trend and next-session guidance remain the useful next step.")
        )
    }

    private static func boundaryValues(
        _ boundary: PowerliftingReference.Boundary, format: Format
    ) -> BoundaryDisplay {
        BoundaryDisplay(
            value: format.fixed(boundary.value, digits: 2),
            lower: format.fixed(boundary.confidenceLower, digits: 2),
            upper: format.fixed(boundary.confidenceUpper, digits: 2)
        )
    }

    private static func categoryTitle(_ category: PowerliftingReference.Category) -> String {
        category == .female ? L10n.text("female competition category") : L10n.text("male competition category")
    }

    private static func positionText(_ position: PowerliftingReference.Position) -> String {
        switch position {
        case .nearBoundary: return L10n.text("Near the edge of the reference range")
        case .withinRange: return L10n.text("Within the reference range")
        case .belowRange: return L10n.text("Below the reference range")
        case .aboveRange: return L10n.text("Above the reference range")
        }
    }

    static func liftTitle(_ lift: PowerliftingReference.Lift) -> String {
        switch lift {
        case .squat: return L10n.text("Squat")
        case .benchPress: return L10n.text("Bench press")
        case .deadlift: return L10n.text("Deadlift")
        }
    }
}
