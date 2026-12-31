import Domain
import Foundation

/// A run beside a lift, judged twice: the acute fatigue of `compatibility`, and what repeating the pairing may cost
/// the qualities the lift trains (`concurrent-training-quality`). The long-term part never changes the verdict or
/// moves a session.
extension ConcurrentFatigue {
    public typealias TrainingQuality = ExerciseProgressionDefaults.TrainingQuality

    public static let qualityEvidence = EvidenceReference(key: "concurrent-training-quality", level: .limited)

    /// Something explicit that decides the day before any training quality does.
    public enum Constraint: Hashable, Sendable {
        case race, pain, illness
    }

    public enum Outlook: Hashable, Sendable {
        /// Repeated in this arrangement, gains in this quality may be somewhat smaller.
        case mayBlunt
        /// The research does not show a loss of this quality in this arrangement.
        case notShown
        /// The times of the two sessions are unknown, and the answer depends on them.
        case timingUnknown
    }

    public struct LongTerm: Hashable, Sendable {
        public let quality: TrainingQuality
        public let outlook: Outlook
        public let evidence: EvidenceReference
    }

    public struct Pairing: Hashable, Sendable {
        /// Fatigue around these two sessions.
        public let acute: Answer
        /// One entry per quality of a same-day pair. Empty across days (not studied), for upper-body work, for
        /// unknown qualities and when a constraint applies.
        public let longTerm: [LongTerm]
        public let constraint: Constraint?
    }

    /// Qualities of the lower-body exercises among `ids`. Upper-body work does not compete with a run.
    public static func lowerBodyQualities(
        of ids: [UUID], exercises: [Exercise], goal: TrainingGoal?
    ) -> Set<TrainingQuality> {
        let lower = lowerBodyExercises(exercises)
        return exercises.filter { lower.contains($0.id) && ids.contains($0.id) }.reduce(into: []) {
            $0.formUnion(ExerciseProgressionDefaults.qualities(of: $1, goal: goal))
        }
    }

    public static func pairing(
        run: Session, lift: Session, qualities: Set<TrainingQuality>, constraint: Constraint? = nil,
        calendar: Calendar = .current, settings: Settings = .init()
    ) -> Pairing {
        let acute = compatibility(of: run, with: [lift], calendar: calendar, settings: settings)
        // A first session without an end time would have its gap measured from its start: unknown instead.
        let endUnknown = acute.reasons.contains { reason in
            guard case let .sameDay(runFirst?, _) = reason else { return false }
            return (runFirst ? run : lift).end == nil
        }
        let longTerm = constraint == nil
            ? longTerm(acute, qualities: qualities, gapKnown: !endUnknown, settings: settings) : []
        return Pairing(acute: acute, longTerm: longTerm, constraint: constraint)
    }

    /// Only a same-day run and leg session carry a `sameDay` reason.
    private static func longTerm(
        _ acute: Answer, qualities: Set<TrainingQuality>, gapKnown: Bool, settings: Settings
    ) -> [LongTerm] {
        for case let .sameDay(_, measured) in acute.reasons {
            let gap = gapKnown ? measured : nil
            return TrainingQuality.allCases.filter(qualities.contains).map { quality in
                // Whole-muscle size is not reduced on average, however close the sessions are.
                let outlook: Outlook = if quality == .size {
                    .notShown
                } else if let gap {
                    gap < settings.sameDayGapHours ? .mayBlunt : .notShown
                } else {
                    .timingUnknown
                }
                return LongTerm(quality: quality, outlook: outlook, evidence: qualityEvidence)
            }
        }
        return []
    }
}
