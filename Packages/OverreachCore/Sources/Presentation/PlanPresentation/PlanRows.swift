import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// A rule explanation with the strength of its evidence, as shown on the Plan screen.
public struct ExplainedLine: Hashable, Sendable {
    public let text: String
    public let evidence: String
    /// "Learn more" for this line (ADR-0030); often empty.
    public let readings: [Reading]

    init(text: String, evidence: EvidenceReference, supporting: EvidenceReference? = nil) {
        self.text = text
        self.evidence = evidence.level.displayName
        self.readings = FurtherReading.readings(for: supporting ?? evidence)
    }
}

/// What to do next: headline plus reasons.
public struct NextBlockState: Hashable, Sendable {
    /// "Strength block in 2 weeks, for 4–6 weeks."
    public let headline: String
    public let continuation: String?
    public let reasons: [ExplainedLine]
}

/// One block of the coming months.
public struct PlanRow: Identifiable, Hashable, Sendable {
    public let id: Int
    public let title: String
    public let isDeload: Bool
    public let start: Date
    public let weeks: Int
}

public struct DeloadRow: Identifiable, Hashable, Sendable {
    public struct Identifier: Hashable, Sendable {
        public let start: CalendarDay
        public let discipline: TrainingDiscipline?
    }

    public let id: Identifier
    public let start: Date
    public let end: Date
    public let reason: ExplainedLine
}

public struct DeloadQuestionRow: Identifiable, Hashable, Sendable {
    public let id: DeloadRow.Identifier
    public let details: DeloadQuestionDetails
}

/// An exercise in the priority-lift picker.
public struct PriorityLiftRow: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String
    public let isSelected: Bool
}

/// A skill goal and its latest observable progression state for Plan and Progress.
public struct SkillGoalRow: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let goal: String
    public let progress: String
}
