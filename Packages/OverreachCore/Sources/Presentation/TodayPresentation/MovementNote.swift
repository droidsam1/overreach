import Analytics
import Domain
import Foundation
import PresentationKit

/// One line about everyday movement in Today (ADR-0010): context for today's training, never a readiness input.
public struct MovementNote: Hashable, Sendable {
    public let text: String
    public let evidence: String?

    struct Schedule {
        let strength: PlannedStrength?
        let routine: Routine?
        let exercises: [Exercise]
        let runs: [PlannedRun]

        var isRest: Bool {
            let hasRest = (strength != nil && strength?.routineID == nil) || runs.contains { $0.purpose == .rest }
            return hasRest && strength?.routineID == nil && runs.allSatisfy { $0.purpose == .rest }
        }

        var hasLegSession: Bool {
            if runs.contains(where: { $0.purpose != .rest && $0.completion == nil }) { return true }
            guard let routine else { return false }
            return exercises.contains { exercise in
                routine.exerciseIDs.contains(exercise.id)
                    && exercise.primaryMuscles.contains(where: { $0.region == .lower })
            }
        }
    }

    /// Localized movement signals and optional activity advice that respects fixed walks and safety guidance.
    static func notes(
        signals: [EverydayMovement.Signal], suggestsRecoveryWalk: Bool, routine: WalkingRoutine, today: CalendarDay,
        format: Format, suggestActivity: Bool = true, hasLegSession: Bool = false
    ) -> [MovementNote] {
        let minutes = { (value: Double) in format.number(value.rounded(), maxFractionDigits: 0) }
        var notes = signals.compactMap { signal -> MovementNote? in
            guard suggestActivity || signal.walkingSpikeDay != nil else { return nil }
            let text = switch signal {
            case let .walkingSpike(day, walked, usual) where day == today:
                L10n.format(
                    "You have walked {1} min today, {2} min more than usual. "
                        + "Your legs may be more tired for leg work or a run.",
                    minutes(walked), minutes(walked - usual)
                )
            case let .walkingSpike(_, walked, usual):
                L10n.format(
                    "Yesterday you walked {1} min, {2} min more than usual. "
                        + "Your legs may be more tired for leg work or a run.",
                    minutes(walked), minutes(walked - usual)
                )
            case let .stepsFarBelowBaseline(days, average, usual):
                L10n.format(
                    "About {1} steps a day over the last {2} days, well under your usual {3}. "
                        + "Very little daily movement can blunt what you get from training: a walk today helps.",
                    format.number(average, maxFractionDigits: 0), String(days),
                    format.number(usual, maxFractionDigits: 0)
                )
            }
            return MovementNote(text: text, evidence: signal.evidence.level.displayName)
        }
        if hasLegSession, signals.contains(where: { $0.walkingSpikeDay != nil }) {
            let cue = L10n.text("Start with an easy warm-up and check how your legs feel before increasing the effort.")
            notes.append(MovementNote(
                text: cue,
                evidence: MovementEvidence.walkingAboveBaseline.level.displayName
            ))
        }
        if suggestsRecoveryWalk {
            let text = recoveryWalkText(for: routine)
            notes.append(MovementNote(text: text, evidence: MovementEvidence.activeRecovery.level.displayName))
        }
        return notes
    }

    /// How long the last heavy leg session was ago, when legs feel sore or it was within three days. Within three
    /// days soreness is expected and the note says so. Soreness 2 or 3 that lasts at least 72 h
    /// (`Settings.lingeringSorenessDays`), or is higher than yesterday on day 3 (`Settings.risingSorenessDay`),
    /// suggests an easier day without changing the readiness colour; otherwise the note only states the fact. Never
    /// a claim about injury or illness. Not for today (nothing has had time to ache) nor for sessions more than a
    /// week back.
    static func legSession(
        _ last: LowerBodyLoad.HeavySession?, soreness: Int?, previousSoreness: Int? = nil, format: Format,
        settings: LowerBodyLoad.Settings = .init()
    ) -> MovementNote? {
        guard let last, (1...7).contains(last.daysSince) else { return nil }
        let sore = (soreness ?? 0) >= 2
        let expected = last.daysSince <= 3
        guard sore || expected else { return nil }
        let days = String(last.daysSince)
        if sore, last.daysSince >= settings.lingeringSorenessDays {
            let text = L10n.format(
                "Your last heavy leg session was {1} days ago and your legs are still sore. Soreness usually fades "
                    + "within about 3 days, so make today easier: no hard run, lighter or no leg work, an easy walk. "
                    + "If the pain is in a joint or tendon, or does not settle, ask a doctor or physio.", days
            )
            return MovementNote(text: text, evidence: LowerBodyLoad.sorenessEvidence.level.displayName)
        }
        if sore, last.daysSince == settings.risingSorenessDay, let previousSoreness,
           (soreness ?? 0) > previousSoreness {
            let text = L10n.format(
                "Your last heavy leg session was {1} days ago and your legs are more sore than yesterday. "
                    + "Make today easier: no hard run, lighter or no leg work, an easy walk. "
                    + "If the pain is in a joint or tendon, or does not settle, ask a doctor or physio.", days
            )
            return MovementNote(text: text, evidence: LowerBodyLoad.sorenessEvidence.level.displayName)
        }
        let text = expected
            ? L10n.format(
                "Your last heavy leg session was {1} days ago. Soreness 1–3 days after is expected; "
                    + "keep today easy or walk.", days
            )
            : L10n.format("Your last heavy leg session was {1} days ago.", days)
        return MovementNote(text: text, evidence: LowerBodyLoad.sorenessEvidence.level.displayName)
    }

    private static func recoveryWalkText(for routine: WalkingRoutine) -> String {
        if routine.hasDog {
            return if let name = dogName(in: routine) {
                L10n.format("Keep your walks with {1} easy today.", name)
            } else {
                L10n.text("Keep your walks with your dog easy today.")
            }
        }
        return routine.walksAreFixed
            ? L10n.text(
                "Keep your usual walks easy today. "
                    + "Easy movement eases soreness and fatigue a little more than full rest."
            )
            : L10n.text("An easy 20–40 min walk can ease soreness and fatigue a little more than full rest.")
    }

    static func dogWalkSummary(
        walks: [WalkBout], answers: [WalkCompanionAnswer], routine: WalkingRoutine,
        during day: DateInterval, format: Format
    ) -> MovementNote? {
        guard !answers.isEmpty || walks.contains(where: { $0.companion == .dog }) else { return nil }
        let tagged = CompanionWalkMatching.tagging(walks, answers: answers)
        let dogWalks = EverydayMovement.removingDuplicateWalks(tagged).filter {
            $0.companion == .dog && $0.start >= day.start && $0.start < day.end
        }
        guard !dogWalks.isEmpty else { return nil }

        let name = dogName(in: routine)
        let count = format.number(Double(dogWalks.count), maxFractionDigits: 0)
        let heading: String
        if let usual = routine.usualWalksPerDay, usual > 0 {
            let usualCount = format.number(Double(usual), maxFractionDigits: 0)
            heading = if let name {
                L10n.format("Walks with {1} today: {2} of your usual {3}.", name, count, usualCount)
            } else {
                L10n.format("Dog walks today: {1} of your usual {2}.", count, usualCount)
            }
        } else {
            heading = if let name {
                L10n.format("Walks with {1} today: {2}.", name, count)
            } else {
                L10n.format("Dog walks today: {1}.", count)
            }
        }

        let minutes = format.number(dogWalks.reduce(0) { $0 + $1.durationSeconds } / 60, maxFractionDigits: 0)
        let distances = dogWalks.compactMap(\.distanceMeters).filter { $0.isFinite && $0 > 0 }
        let detail: String
        if distances.count == dogWalks.count {
            let kilometers = format.number(distances.reduce(0, +) / 1_000, maxFractionDigits: 2)
            detail = L10n.format("{1} min, {2} km", minutes, kilometers)
        } else {
            detail = L10n.format("{1} min", minutes)
        }
        return MovementNote(text: "\(heading) \(detail)", evidence: nil)
    }

    private static func dogName(in routine: WalkingRoutine) -> String? {
        guard routine.hasDog, let name = routine.dogName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty else { return nil }
        return name
    }
}

extension EverydayMovement.Signal {
    var walkingSpikeDay: CalendarDay? {
        if case let .walkingSpike(day, _, _) = self { return day }
        return nil
    }
}
