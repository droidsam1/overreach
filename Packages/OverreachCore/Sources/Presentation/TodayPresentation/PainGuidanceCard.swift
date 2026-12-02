import Analytics
import Domain
import Foundation
import PresentationKit

/// The card on Today for today's localized pain report (ADR-0051): what to do with the area, never a diagnosis.
/// It has no effect on the readiness light.
public struct PainGuidanceCard: Hashable, Sendable {
    public enum Emphasis: Hashable, Sendable { case urgent, caution, calm }

    public let title: String
    public let body: String
    public let footnote: String
    public let emphasis: Emphasis

    init(_ result: LocalizedPainGuidance.Result) {
        let area = result.zone.displayName.lowercased()
        var body: String
        switch result.level {
        case .seeClinicianNow:
            title = L10n.text("See a clinician before training this area")
            body = L10n.format(
                "What you reported should not wait. Don't load your {1} today and see a clinician before training it.",
                area
            )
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
                "Train other areas as usual. For your {1}, reduce range, load or eccentric work, "
                    + "and stop if pain goes above {2}/10 or hasn't settled by the next morning.",
                area, String(LocalizedPainGuidance.Settings().toleratedSeverity)
            )
            emphasis = .caution
        case .expectedSoreness:
            title = L10n.text("Soreness is expected")
            body = L10n.format(
                "Soreness spread through the muscle after hard work is expected and usually fades within a few days. "
                    + "Easy movement helps. Avoid heavy eccentric work for your {1} until it fades.",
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
