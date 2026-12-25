/// The behavior that made a recommendation: a stable rule family and its revision (ADR-0073).
public struct PolicyRevision: Codable, Hashable, Sendable {
    public let family: String
    public let revision: Int

    public init(family: String, revision: Int) {
        self.family = family
        self.revision = revision
    }
}
