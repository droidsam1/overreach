import Domain
import PresentationKit

extension PlanModel {
    /// Priority lifts only matter for a strength goal.
    public var showsPriorityLifts: Bool { goalKind == .strength }
    public var priorityLiftCount: Int { profile.goal?.priorityLifts.count ?? 0 }

    public var priorityLiftRows: [PriorityLiftRow] {
        let selected = Set(profile.goal?.priorityLifts ?? [])
        return Exercise.byDisplayName(SearchText.filter(catalog, by: priorityLiftSearch)).map {
            PriorityLiftRow(id: $0.id, name: $0.displayName, isSelected: selected.contains($0.id))
        }
    }
}
