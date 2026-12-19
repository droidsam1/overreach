import Foundation

/// A cycling or swimming session recorded by an external source.
public struct CardioActivity: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        case cycling, indoorCycling, swimming
    }

    public let id: String
    public let source: DataSourceKind
    public let kind: Kind
    public let name: String?
    public let startedAt: Date
    public let durationSeconds: Double
    public let distanceMeters: Double?
    public let averageHeartRate: Double?

    public init(
        id: String, source: DataSourceKind, kind: Kind, name: String? = nil, startedAt: Date,
        durationSeconds: Double, distanceMeters: Double? = nil, averageHeartRate: Double? = nil
    ) {
        self.id = id
        self.source = source
        self.kind = kind
        self.name = name
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.averageHeartRate = averageHeartRate
    }
}
