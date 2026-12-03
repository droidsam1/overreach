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
    let needsCareToday: Bool
    let needsEmergencyCare: Bool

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
        needsCareToday = result.needsCareToday
        needsEmergencyCare = result.reasons.contains(.redFlag(.saddleNumbnessOrBladderChange))
        var body: String
        switch result.level {
        case .seeClinicianNow:
            if needsEmergencyCare {
                title = L10n.text("Get emergency medical help now")
                body = L10n.text("Stop training and go to an emergency department now.")
            } else if needsCareToday {
                title = L10n.text("Get medical care today")
                body = L10n.text("Skip training and get medical care today.")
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
            title = L10n.text("Pause exercises that bring on the pain")
            body = L10n.format(
                "Avoid exercises that bring on pain in your {1}. If the pain persists, returns or worsens, "
                    + "get it assessed before loading the area again.", area
            )
            emphasis = .caution
        case .expectedSoreness:
            title = L10n.text("Soreness is expected")
            body = L10n.format(
                "Soreness spread through the muscle after hard work often fades within a few days. "
                    + "If you move as usual, keep effort light when loading your {1}.",
                area
            )
            emphasis = .calm
        }
        if result.pausesRunning && !result.needsCareToday {
            body += " " + L10n.text(
                "Pause running for now."
            )
        }
        self.body = body
        footnote = HealthAdviceText.disclaimer
    }
}
