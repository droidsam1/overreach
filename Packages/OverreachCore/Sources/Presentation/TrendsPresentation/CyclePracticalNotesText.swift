import Analytics
import Domain
import Foundation
import PresentationKit

/// The practical notes of the cycle screen (`cycle-practical-notes`, spec S12), shown only when relevant.
extension CycleModel {
    /// What the screen shows today, which the notes depend on.
    struct NoteContext {
        let phase: CyclePhase?
        let nextPeriod: NextPeriod?
        let heat: RunHeatContext.Tier?
        let dates: CycleDateText
    }

    func practicalNotes(_ record: CycleRecord, history: CycleHistory, context: NoteContext) -> [Note] {
        var notes: [Note] = []
        let paused = record.profile.isPregnantOrBreastfeeding
        if !paused, CyclePracticalNotes.runsWarmer(heat: context.heat, phase: context.phase) {
            notes.append(practical(L10n.text("You may run warmer today."), CyclePracticalNotes.evidence))
        }
        var predicted: ClosedRange<CalendarDay>?
        if !paused, case .range(let range, _, _) = context.nextPeriod { predicted = range }
        if let day = CyclePracticalNotes.raceDay(
            goal: record.profile.goal, predicted: predicted, history: history, calendar: calendar
        ) {
            let text = L10n.format(
                "Your race or goal date, {1}, may fall during your period. "
                    + "Make a checklist of what you usually need for your period.",
                context.dates(day)
            )
            notes.append(practical(text, CyclePracticalNotes.raceEvidence))
        }
        if CyclePracticalNotes.asksFerritinCheck(
            history: history, isNaturalCycle: record.isNaturalCycle, calendar: calendar
        ) {
            let text = L10n.text("Heavy bleeding is linked to low iron. Consider asking a doctor for a ferritin check.")
            notes.append(practical(text, CyclePracticalNotes.evidence))
        }
        return notes
    }

    /// The highest heat tier left in today's stored forecast; no weather request is made for this note.
    func heatToday() async -> RunHeatContext.Tier? {
        guard let weather, let area = weatherArea(),
              let forecast = await weather.cachedForecast(for: area),
              let day = calendar.dateInterval(of: .day, for: now())
        else { return nil }
        let time = now()
        return forecast.hours
            .filter { $0.date < day.end && $0.date.addingTimeInterval($0.duration) > time }
            .compactMap {
                RunHeatContext.tier(temperatureCelsius: $0.temperatureCelsius, humidityPercent: $0.humidityPercent)
            }
            .max { $0.rawValue < $1.rawValue }
    }

    private func practical(_ text: String, _ reference: EvidenceReference) -> Note {
        Note(text: text, evidence: L10n.format("Evidence: {1}", reference.level.displayName))
    }
}
