import Domain
import Foundation
import PresentationKit

/// One past session as shown in the list.
public struct SessionSummary: Identifiable, Hashable, Sendable {
    public let session: StrengthSession
    public let exerciseNames: [String]
    public let workingSets: Int
    public let tonnageKg: Double
    var matchedSources: [DataSourceKind] = []
    var weightUnit = WeightUnit.kilograms
    var rotationOutcomes: [RotationAdjustment.Outcome] = []

    public var rotationLabels: [String] {
        RotationAdjustment.Action.allCases.filter { action in
            rotationOutcomes.contains { $0.action == action }
        }.map {
            switch $0 {
            case .swapped: L10n.text("Swapped in rotation")
            case .postponed: L10n.text("Postponed in rotation")
            case .capped: L10n.text("Rotation effort capped")
            }
        }
    }

    var sources: [DataSourceKind] {
        [session.source] + matchedSources.filter { $0 != session.source }
    }

    public var sourceText: String { sources.map(\.displayName).joined(separator: " · ") }

    public var id: UUID { session.id }
    public var title: String { session.name }
    public var date: Date { session.startedAt }
    /// "Squat (Barbell), Leg Press"
    public var exerciseList: String { exerciseNames.joined(separator: ", ") }

    /// "12 sets · 3,450 kg"
    public func statsLine(format: Format? = nil) -> String {
        let format = format ?? Format(weightUnit: weightUnit)
        return L10n.format("{1} sets · {2}", workingSets, format.weight(tonnageKg, maxFractionDigits: 0))
    }
}

/// One past session as shown in its detail screen.
public struct SessionDetail: Sendable {
    public struct SetLine: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let number: Int
        /// "80 kg × 5 @ 8 (warm-up)"
        public let text: String
        /// "e1RM 93.3" for working sets with weight and reps.
        public let estimatedOneRepMax: String?
    }

    public struct Entry: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let name: String
        public let sets: [SetLine]
        public let notes: String?
        /// `false` for an exercise left unfinished: shown, but ignored by the progression engine.
        public let countsForProgression: Bool
    }

    public let id: UUID
    public let name: String
    public let startedAt: Date
    public let durationSeconds: TimeInterval?
    public let workingSets: String
    public let volume: String
    public let focus: String?
    public let notes: String?
    public let entries: [Entry]
    public let recording: HistoryStrengthActivity?
    public let sourceText: String
    public let rotationLabels: [String]
}

/// The latest completed set of an exercise the athlete searched for: "What did I lift last time?"
public struct LastExerciseResult: Identifiable, Hashable, Sendable {
    public let sessionID: UUID
    public let exerciseName: String
    public let date: Date
    /// Working sets, as "80 kg × 5 @ 8".
    public let sets: [String]
    public var id: UUID { sessionID }
}
