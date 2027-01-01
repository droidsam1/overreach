import Foundation

/// Text shared by every card that gives health-facing advice (ADR-0052).
public enum HealthAdviceText {
    public static var clinicianMessage: String {
        L10n.text("Talk to a doctor about these signs. A clinician can assess the cause.")
    }

    /// The footnote of advice built from published evidence and coaching heuristics, never from a clinician.
    public static var disclaimer: String {
        L10n.text("Suggestion based on published evidence and coaching heuristics. Not a diagnosis or medical advice.")
    }
}
