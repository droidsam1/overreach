import Analytics
import Domain
import Foundation
import PresentationKit

/// The card on Today for today's localized pain report (ADR-0051): what to do with the area, never a diagnosis.
/// It has no effect on the readiness light. On Today it is the hero's reason line and a link to the full card under
/// Why, so it never adds a block (ADR-0041).
public struct PainGuidanceCard: Hashable, Sendable {
    public enum Emphasis: Hashable, Sendable { case urgent, caution, calm }

    public let title: String
    public let body: String
    public let footnote: String
    public let emphasis: Emphasis

    /// The one sentence for the hero's reason line.
    public var reason: String { title }

    /// The text link under the reason that opens the full guidance under Why.
    public var linkTitle: String {
        switch emphasis {
        case .calm: L10n.text("What to do about the soreness")
        case .urgent, .caution: L10n.text("What to do about the pain")
        }
    }

    init(_ result: LocalizedPainGuidance.Result) {
        let area = result.zone.displayName.lowercased()
        var body: String
        switch result.level {
        case .seeClinicianNow:
            if result.needsCareToday {
                title = L10n.text("Get medical care today")
                body = L10n.format(
                    "What you reported needs medical care today. Don't train your {1} until you have been seen.", area
                )
            } else {
                title = L10n.text("See a clinician before training this area")
                body = L10n.format(
                    "What you reported should not wait. Don't load your {1} today and see a clinician before "
                        + "training it.",
                    area
                )
            }
            emphasis = .urgent
        case .modifyAndSeeClinician:
            title = L10n.text("Change your training and get it checked")
            body = L10n.format("Change or skip exercises that load your {1} and book a clinician review.", area)
            if result.episodeDays >= LocalizedPainGuidance.Settings().longEpisodeDays {
                body += " " + L10n.format("You have reported it for {1} days.", String(result.episodeDays))
            }
            emphasis = .caution
        case .modifyLoad:
            title = L10n.text("Train around this area")
            body = L10n.format(
                "Train other areas as usual. Keep training your {1} if pain stays at {2}/10 or less "
                    + "and settles by the next morning; adjust range, load or tempo to stay there.",
                area, String(LocalizedPainGuidance.Settings().toleratedSeverity)
            )
            emphasis = .caution
        case .expectedSoreness:
            title = L10n.text("Soreness is expected")
            body = L10n.format(
                "Soreness spread through the muscle after hard work is expected and usually fades within a few days. "
                    + "Training your {1} again is not harmful, but it is weaker until the soreness fades, "
                    + "so keep its load light. Easy movement helps.",
                area
            )
            emphasis = .calm
        }
        if result.pausesRunning {
            body += " " + L10n.text(
                "Pause running for now; low-impact cardio such as cycling or swimming is an option if it is pain-free."
            )
        }
        self.body = body
        footnote = HealthAdviceText.disclaimer
    }
}
