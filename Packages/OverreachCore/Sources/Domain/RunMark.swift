import Foundation

/// A run the athlete marked as a 12-minute time trial. Apple Health runs are not stored by the app, so the mark
/// keeps the run's identity instead (ADR-0062, ADR-0018).
public struct RunMark: Hashable, Codable, Sendable {
    public var id: String
    public var source: DataSourceKind
    public var startedAt: Date

    public init(id: String, source: DataSourceKind, startedAt: Date) {
        self.id = id
        self.source = source
        self.startedAt = startedAt
    }

    public init(_ run: RunActivity) {
        self.init(id: run.id, source: run.source, startedAt: run.startedAt)
    }

    public func matches(_ run: RunActivity) -> Bool {
        run.id == id && run.source == source && run.startedAt == startedAt
    }
}
