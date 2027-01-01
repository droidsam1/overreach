import Foundation
import Domain

/// An optional, locally registered protocol. Nothing here is written to the app backup.
struct ProspectiveInput: Codable {
    enum Exposure: String, Codable, CaseIterable { case nextSet, session, block, deload, pairing }
    enum Response: String, Codable, CaseIterable { case accepted, declined, overridden, unobserved }
    enum Measure: String, Codable, CaseIterable { case strength, running, recovery }
    struct Decision: Codable {
        var id: UUID
        var policy: PolicyRevision?
        var sport: TrainingDiscipline
        var exposure: Exposure
        var day: String
        var response: Response
        /// For next-set offers, the ID of the saved recommendation record.
        var recommendationID: UUID?
    }
    enum Change: String, Codable, CaseIterable { case higher, same, lower }
    struct FollowUp: Codable {
        var decisionID: UUID
        var policy: PolicyRevision
        var measure: Measure
        var day: String
        /// Strength session UUID or source run ID in the backup.
        var sessionID: String
        /// The registered comparison conditions were checked locally.
        var comparable: Bool
        /// Direction of the prespecified local measure, if actually observed.
        var change: Change? = nil
    }
    var consent: Bool
    var start: String
    /// First day excluded after withdrawal or a stop. Nil means the full four weeks.
    var stoppedOn: String?
    var decisions: [Decision]
    var followUps: [FollowUp]
}
