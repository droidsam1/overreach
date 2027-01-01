import Foundation
import Domain

/// An optional, locally registered protocol. Nothing here is written to the app backup.
struct ProspectiveInput: Codable {
    enum Exposure: String, Codable, CaseIterable { case nextSet, session, block, deload, pairing }
    enum Response: String, Codable, CaseIterable { case accepted, declined, overridden, unobserved, ignored, unknown }
    enum Measure: String, Codable, CaseIterable { case strength, strengthRPE, running, recovery }
    struct Decision: Codable {
        var id: UUID
        var policy: PolicyRevision?
        var sport: TrainingDiscipline
        var exposure: Exposure
        var day: String
        var response: Response
        /// For next-set offers, the ID of the saved recommendation record.
        var recommendationID: UUID?
        var routineID: UUID?
        var outcomeDefinition: String?
        var order: Int?
        var automaticPreference: Bool?
        var evidenceID: UUID?
        /// Prespecified longitudinal measures. Defaults to the sport's performance measures.
        var measures: [Measure]?
        /// Required to order a decision and follow-up on the same UTC day.
        var shownAt: Date?
    }
    enum Change: String, Codable, CaseIterable { case higher, same, lower }
    struct Context: Codable, Equatable {
        var comparisonID: UUID
        var baselineSessionID: String
        var nextSessionID: String
        var confirmed: Bool
        var firstNightID: String?
        var secondNightID: String?
        var device: String?
        var firstNightEnd: Date?
        var secondNightStart: Date?
        var positiveBaseline: Bool?
        var firstDeviceID: String?
        var secondDeviceID: String?
        var pairingControlID: UUID?
        var standaloneSessionID: String?
        var legDemand: String?
        var runType: String?
        var intervalSeconds: Double?
        var timestamps: [Date]?
        var blockID: UUID?
        var deloadAccepted: Bool?
        var decisionID: UUID?
        var evidenceSessionID: String?
        var evidenceTime: Date?
        var otherSessionID: String?
    }
    struct PairingControl: Codable {
        var id: UUID
        var decisionID: UUID
        var pairedSessionID: String
        var standaloneSessionID: String
        var secondSport: TrainingDiscipline
        var legDemand: String
        var runType: String
        var confirmed: Bool
    }
    struct PlanSession: Codable {
        var id: UUID
        var originalDay: String
        var revisedDay: String?
        var completedDay: String?
        var change: String?
    }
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
        var context: Context?
        var change: Change?
    }
    var consent: Bool
    var start: String
    /// First day excluded after withdrawal or a stop. Nil means the full four weeks.
    var stoppedOn: String?
    struct AdverseReport: Codable {
        var day: String
        var requiresStop: Bool
    }
    var stopReason: String?
    var adverseReports: [AdverseReport]?
    var pairingControls: [PairingControl]?
    var plan: [PlanSession]?
    var decisions: [Decision]
    var followUps: [FollowUp]
}
