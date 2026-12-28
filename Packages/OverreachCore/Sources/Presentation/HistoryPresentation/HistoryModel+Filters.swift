import Domain
import PresentationKit

extension HistoryModel {
    public var sourceOptions: [Option<DataSourceKind>] {
        var available = Set(timeline.flatMap { $0.sources })
        if let sourceFilter { available.insert(sourceFilter) }
        return DataSourceKind.allCases.filter { available.contains($0) }.map {
            Option(value: $0, name: $0.displayName)
        }
    }

    public var filterSummary: String {
        [activityFilter == .all ? nil : activityFilter.title, sourceFilter?.displayName]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
