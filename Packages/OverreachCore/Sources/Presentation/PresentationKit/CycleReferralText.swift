import Analytics
import Domain

/// The sentences of the urgent referral (S8). No sentence names a condition.
public enum CycleReferralText {
    public static var title: String { L10n.text("Seek care now") }

    /// One sentence per predicate, plus the note about the pregnancy-or-breastfeeding toggle when it applies.
    public static func notes(_ urgent: [CycleReferral.Urgent]) -> [String] {
        var notes = urgent.map(note)
        let fromToggle = urgent.contains { item in
            switch item {
            case .bleedingInPregnancy(true), .faintOrPainInPregnancy(true): true
            default: false
            }
        }
        if fromToggle {
            notes.append(L10n.text(
                "If you are breastfeeding and not pregnant, set your situation to Postpartum or breastfeeding."
            ))
        }
        return notes
    }

    private static func note(_ urgent: CycleReferral.Urgent) -> String {
        switch urgent {
        case .soakingHourly: L10n.text("You logged soaking a pad or tampon every hour for several hours.")
        case .faintWithHeavyBleeding: L10n.text("You logged fainting or dizziness with heavy bleeding.")
        case .bleedingInPregnancy(false): L10n.text("Bleeding was recorded during pregnancy.")
        case .bleedingInPregnancy(true):
            L10n.text("Bleeding was recorded while pregnancy or breastfeeding is on.")
        case .faintOrPainInPregnancy(false):
            L10n.text("You logged fainting, dizziness or strong pain during pregnancy.")
        case .faintOrPainInPregnancy(true):
            L10n.text("You logged fainting, dizziness or strong pain while pregnancy or breastfeeding is on.")
        }
    }
}
