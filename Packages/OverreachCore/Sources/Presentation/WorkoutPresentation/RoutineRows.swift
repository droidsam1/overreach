import Domain
import Foundation
import PresentationKit

/// One routine as shown in the list.
public struct RoutineRow: Identifiable, Hashable, Sendable {
    public let routine: Routine
    /// "Squat, Leg Press, Calf Raise"
    public let exerciseList: String
    public let focus: String?
    /// The plan's or the rotation's next session.
    public var isNext: Bool = false
    /// "Done 3 weeks ago", "Not done yet"
    public var lastDone: String?
    /// An optional routine of the running block (skill, mobility): offered, never counted as planned or missed.
    public var isOptional: Bool = false
    /// "Skill" or "Mobility"; `nil` for a strength routine.
    public var kindLabel: String? { routine.nonStrengthKindName }
    /// "Next" on the next session, "Optional" on an optional routine of the running block.
    public var badge: String? {
        if isNext { return L10n.text("Next") }
        return isOptional ? L10n.text("Optional") : nil
    }
    /// "Mobility · Hip focus · Done 3 weeks ago"
    public var caption: String { [kindLabel, focus, lastDone].compactMap(\.self).joined(separator: " · ") }

    public var id: UUID { routine.id }
    public var name: String { routine.name }
}

/// The session a training plan has next, as shown at the top of Train.
public struct UpNextRow: Hashable, Sendable {
    public let routine: Routine
    /// "Upper A"
    public let title: String
    /// "Strength · week 2 of 6"
    public let detail: String
    /// "Bench Press, Row"
    public let exerciseList: String
    /// "This week: 1 of 3 sessions"
    public let weekProgress: String?
}
