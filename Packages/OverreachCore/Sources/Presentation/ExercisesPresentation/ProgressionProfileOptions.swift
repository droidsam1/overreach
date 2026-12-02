import Domain
import PresentationKit

extension ExerciseProgressionProfile {
    var optionName: String {
        switch self {
        case .primary: L10n.text("Primary strength lift")
        case .deadlift: L10n.text("Deadlift strength lift")
        case .compound: L10n.text("Compound accessory")
        case .unilateral: L10n.text("Unilateral accessory")
        case .bodyweightStrength: L10n.text("Bodyweight strength")
        case .bodyweightAccessory: L10n.text("Bodyweight accessory")
        case .assistedBodyweight: L10n.text("Assisted bodyweight")
        case .isolation: L10n.text("Isolation")
        case .highRepAccessory: L10n.text("Higher-rep accessory")
        case .dynamicCore: L10n.text("Dynamic core")
        case .isometric: L10n.text("Isometric hold")
        case .power: L10n.text("Power exercise")
        case .conditioning: L10n.text("Conditioning exercise")
        }
    }
}
