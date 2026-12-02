import Domain
import Foundation
import PresentationKit

/// Names of the localized pain answers (ADR-0051). Plain words, never a diagnosis.
extension LocalizedPain.Zone {
    var displayName: String {
        switch self {
        case .neckUpperBack: L10n.text("Neck or upper back")
        case .shoulder: L10n.text("Shoulder")
        case .elbowWristHand: L10n.text("Elbow, wrist or hand")
        case .lowerBack: L10n.text("Lower back")
        case .hipGroin: L10n.text("Hip or groin")
        case .thigh: L10n.text("Thigh")
        case .knee: L10n.text("Knee")
        case .shinCalfAchilles: L10n.text("Shin, calf or Achilles")
        case .ankleFoot: L10n.text("Ankle or foot")
        }
    }
}

extension LocalizedPain.RedFlag {
    var displayName: String {
        switch self {
        case .cannotBearWeight: L10n.text("I can't put weight on it")
        case .pointOnBone: L10n.text("Pain when pressing one point on the bone")
        case .nightOrRestPain: L10n.text("Pain at night or at rest that doesn't change with movement")
        case .numbnessOrWeakness: L10n.text("Numbness, tingling or weakness")
        case .lockingOrGivingWay: L10n.text("The joint locks or gives way")
        case .darkUrineAfterSevereSoreness: L10n.text("Dark urine after extreme soreness")
        case .feverWithJointPain: L10n.text("Fever with joint pain")
        case .saddleNumbnessOrBladderChange:
            L10n.text("Numbness between the legs or new bladder or bowel problems")
        }
    }
}
