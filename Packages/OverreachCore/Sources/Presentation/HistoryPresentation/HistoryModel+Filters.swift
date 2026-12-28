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
    public var hasFilters: Bool { activityFilter != .all || sourceFilter != nil }
    public var isSearching: Bool { !SearchText.normalize(searchText).isEmpty }
    var isFiltering: Bool { hasFilters || isSearching }

    public func clearFilters() {
        activityFilter = .all
        sourceFilter = nil
        searchText = ""
    }
}
