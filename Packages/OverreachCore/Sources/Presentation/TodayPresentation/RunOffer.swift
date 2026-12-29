import Analytics
import Domain
import Foundation
import PresentationKit

/// "Optional easy run with Luna": a soft offer on a rest day with a good run window (ADR-0041 keeps the rest
/// hero; this is one secondary line). Skipping it costs nothing: no streak, no wording about missing a day.
public struct RunOffer: Hashable, Sendable {
    /// "Optional easy run with Luna". Without a dog: "Optional easy run".
    public let title: String
    /// The run/walk example, e.g. "2 km easy · walk 1 km · 1 km easy". `nil` when there is no progression to show.
    public let plan: String?
    /// Why this day suits a run, for the details.
    public let reason: String
    /// Why the example looks like this, for the details.
    public let explanation: String?
    /// "Another calendar window: Thursday"; `nil` when no other window is left in the cycle.
    public let fallback: String?
    /// "Not today": hides the offer for the rest of the day.
    public let dismissTitle: String

    public var summary: String { [title, plan].compactMap { $0 }.joined(separator: " · ") }

    public var accessibilityLabel: String { [summary, fallback].compactMap { $0 }.joined(separator: ". ") }

    struct Facts {
        let windows: [RunWindow]
        let today: CalendarDay
        let routine: WalkingRoutine
        let companionSlots: RunCompanionSlots?
        let progression: RunWalkProgression.Result?
        let legResponse: CheckIn.LegResponse?
        let calendar: Calendar
        let format: Format
    }

    struct Schedule {
        let runs: [PlannedRun]
        let strength: [PlannedStrength]
        let targetDay: CalendarDay?
    }

    /// Dated commitments take precedence over the inferred rotation, including explicit rest days.
    static func applyingSchedule(
        to windows: [RunWindow], today: CalendarDay, schedule: Schedule, calendar: Calendar
    ) -> [RunWindow] {
        let runs = schedule.runs
        let strength = schedule.strength
        let targetDay = schedule.targetDay
        let dated = strength.filter { $0.day >= today && $0.routineID != nil }
        let occupied = Set(runs.map(\.day) + strength.map(\.day))
        return windows.filter {
            !occupied.contains($0.day)
                && !EasyRunAdvisor.isNearEvent(on: $0.day, targetDay: targetDay, schedule: runs, calendar: calendar)
        }.map { window in
            let tomorrow = window.day.adding(days: 1, calendar: calendar)
            guard !dated.isEmpty || strength.contains(where: { $0.day == tomorrow }) else { return window }
            let reason: RunWindow.Reason = dated.contains { $0.day == tomorrow }
                ? .plannedStrengthTomorrow : .plannedCalendar
            return RunWindow(day: window.day, quality: window.quality, reason: reason)
        }
    }

    /// The offer for today, or `nil` when today is not a rest day with a good window.
    static func make(_ facts: Facts) -> RunOffer? {
        let usable = facts.windows.filter { $0.quality != .avoid }
        guard let window = usable.first(where: { $0.day == facts.today }) else { return nil }
        let style = Date.FormatStyle(
            locale: facts.format.locale, calendar: facts.calendar, timeZone: facts.calendar.timeZone
        )
        let future = usable.filter { $0.day > facts.today }
        let preferred = future.first { facts.companionSlots?.prefersDog(on: $0.day, calendar: facts.calendar) == true }
        let fallback = (preferred ?? future.first).map {
            let date = $0.day.startDate(in: facts.calendar).formatted(style.weekday(.wide).month(.abbreviated).day())
            return L10n.format("Another calendar window: {1}", date)
        }
        let progression = facts.progression.flatMap { $0.phase == .goalReached || $0.blocks.isEmpty ? nil : $0 }
        return RunOffer(
            title: title(facts),
            plan: progression.map { RunningOption.progressionLine($0.blocks, format: facts.format) },
            reason: windowReason(window.reason, legResponse: facts.legResponse),
            explanation: progression.map { RunningOption.progressionExplanation($0, format: facts.format) },
            fallback: fallback, dismissTitle: L10n.text("Not today")
        )
    }

    private static func title(_ facts: Facts) -> String {
        let routine = facts.routine
        guard routine.hasDog else { return L10n.text("Optional easy run") }
        if let slots = facts.companionSlots, slots.hasLearnedSlots,
           !slots.prefersDog(on: facts.today, calendar: facts.calendar) {
            return L10n.text("Optional easy run")
        }
        let name = routine.dogName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty
            ? L10n.text("Optional easy run with your dog")
            : L10n.format("Optional easy run with {1}", name)
    }

    static func windowReason(_ reason: RunWindow.Reason, legResponse: CheckIn.LegResponse?) -> String {
        let legNote = legResponse == .heavy ? L10n.text("You reported heavy legs today.") : nil
        return [calendarReason(reason), legNote].compactMap { $0 }.joined(separator: " ")
    }

    private static func calendarReason(_ reason: RunWindow.Reason) -> String {
        switch reason {
        case .plannedStrengthTomorrow:
            L10n.text("A strength session is planned for tomorrow, so keep this run short and easy.")
        case .plannedCalendar:
            L10n.text("No session is scheduled for this day.")
        case .awayFromLowerBody:
            L10n.text("No leg-heavy strength session is projected for the day before or after this run.")
        case .beforeHeavyLower(let slot), .beforeModerateLower(let slot):
            L10n.format(
                "Your {1} strength session is projected for tomorrow, so keep this run short and easy.", slot.name
            )
        case .afterModerateLower(let slot):
            L10n.format("Your {1} strength session worked your legs yesterday. Keep this run easy.", slot.name)
        case .afterHeavyLower(let slot):
            L10n.format("Your leg-heavy {1} strength session was yesterday. Leave room for recovery.", slot.name)
        }
    }
}
