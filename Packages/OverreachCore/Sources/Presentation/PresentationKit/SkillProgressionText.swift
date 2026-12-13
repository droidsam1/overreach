import Analytics
import Domain
import Foundation

public extension SkillProgression.Status {
    var displayName: String {
        switch self {
        case .unknown: L10n.text("Unknown")
        case .progressing: L10n.text("Progressing")
        case .holding: L10n.text("Holding")
        case .regressing: L10n.text("Regressing")
        }
    }
}

public extension SkillProgression.Result {
    var goalText: String {
        switch measure {
        case .holdSeconds: L10n.format("Hold target: {1} s", Int(target))
        case .reps: L10n.format("Repetition target: {1}", Int(target))
        case .level: L10n.format("Target level: {1}", Int(target))
        }
    }

    var summary: String {
        let observed: String
        if let latest {
            switch measure {
            case .holdSeconds: observed = L10n.format("Latest: {1} s", Int(latest))
            case .reps: observed = L10n.format("Latest: {1} reps", Int(latest))
            case .level: observed = L10n.format("Latest level: {1}", Int(latest))
            }
        } else {
            observed = L10n.text("No logged skill sets yet")
        }
        return "\(status.displayName) · \(observed) · \(evidence.level.displayName)"
    }
}
