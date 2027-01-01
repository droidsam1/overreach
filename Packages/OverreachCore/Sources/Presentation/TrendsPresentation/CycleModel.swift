import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

/// The cycle screen: cycle day, estimated phase, next-period range and referral notes.
@MainActor
@Observable
public final class CycleModel {
    public struct Phase: Equatable, Sendable {
        public let phase: CyclePhase
        public let name: String
        /// How it was estimated.
        public let method: String
        /// Why it is only a rough estimate.
        public let caveats: [String]
        public let isFromLHTest: Bool
    }

    public enum NextPeriod: Equatable, Sendable {
        case range(ClosedRange<CalendarDay>, text: String, evidence: String)
        /// The range has passed: no new date is shown.
        case late(title: String, advice: String)
        case unavailable(String)
    }

    public struct Note: Equatable, Sendable {
        public let text: String
        public let evidence: String
    }

    public struct Screen: Equatable, Sendable {
        public let mode: CycleTrackingMode
        /// No period is known yet in a natural cycle: ask for the last one and the situation.
        public let showsFirstUse: Bool
        /// 1 = first day of the latest period. Natural cycle only.
        public let cycleDay: Int?
        public let phase: Phase?
        /// Where the luteal phase probably started, from a logged LH test, once "likely fertile" has ended.
        public let lutealNote: Note?
        /// The general phase texts apply: a natural cycle with nothing to seek care for now.
        public let showsPhaseGuide: Bool
        /// Only with a positive LH test logged in the current cycle.
        public let fertile: CycleFertility?
        /// Natural cycle only.
        public let nextPeriod: NextPeriod?
        /// The only summary on hormonal contraception, with today's symptoms.
        public let lastBleeding: String?
        public let todaySymptoms: [String]
        /// Why there is no estimate, or why it may be missing something.
        public let notice: String?
        /// Heading of the urgent notes; `nil` without one.
        public let urgentTitle: String?
        public let urgent: [Note]
        /// Heading of the notes worth discussing; `nil` without one.
        public let discussionTitle: String?
        public let discussion: [Note]
        /// Long cycles still waiting for an answer.
        public let missedLogQuestions: [MissedLogQuestion]
        /// Heat, race and iron notes; none while care is needed now.
        public let practicalNotes: [Note]
    }

    public enum State: Equatable, Sendable {
        case loading
        case trackingOff
        case ready(Screen)
        case failed(String)
    }

    public private(set) var state: State = .loading
    /// Why the last answer about a missed log was not saved.
    public internal(set) var answerError: String?
    public var disclaimer: String { HealthAdviceText.disclaimer }
    public var contraceptionWarning: String { L10n.text("Not contraception: no day is shown as safe.") }

    /// The one line under the row that opens the screen.
    public var summary: String? {
        guard case .ready(let screen) = state, let day = screen.cycleDay else { return nil }
        return L10n.format("Cycle day {1}", day)
    }

    /// The log sheet of today.
    public func todayLogModel() -> CycleLogModel {
        CycleLogModel(day: CalendarDay(now(), calendar: calendar), logs: logs, cycle: cycle)
    }

    public func setupModel() -> CycleSetupModel {
        CycleSetupModel(cycle: cycle, logs: logs, profiles: profiles, calendar: calendar, now: now)
    }

    /// - Parameter month: any day of the month to open; today's by default.
    public func calendarModel(month: CalendarDay? = nil) -> CycleCalendarModel {
        CycleCalendarModel(
            cycle: cycle, logs: logs, profiles: profiles, calendar: calendar, locale: locale, now: now,
            month: month
        )
    }

    public func historyModel() -> CycleHistoryModel {
        CycleHistoryModel(
            cycle: cycle, logs: logs, profiles: profiles, calendar: calendar, locale: locale, now: now
        )
    }

    /// `nil` when the app gave nothing to read training with.
    public func patternsModel() -> CyclePatternsModel? {
        patterns.map {
            CyclePatternsModel(
                training: $0, profiles: profiles, calendar: calendar, locale: locale, now: now
            )
        }
    }

    private let patterns: CyclePatternsModel.Training?
    private let cycle: any CycleSource
    let logs: any CycleLogRepository
    private let profiles: any ProfileRepository
    let calendar: Calendar
    private let locale: Locale
    let now: @Sendable () -> Date
    let weather: (any WeatherSource)?
    let weatherArea: @Sendable () -> WeatherArea?
    private var loads = 0

    public init(
        cycle: any CycleSource, logs: any CycleLogRepository, profiles: any ProfileRepository,
        calendar: Calendar = .current, locale: Locale = .current, now: @escaping @Sendable () -> Date = { Date() },
        weather: (any WeatherSource)? = nil, weatherArea: @escaping @Sendable () -> WeatherArea? = { nil },
        patterns: CyclePatternsModel.Training? = nil
    ) {
        self.patterns = patterns
        self.cycle = cycle
        self.logs = logs
        self.profiles = profiles
        self.calendar = calendar
        self.locale = locale
        self.now = now
        self.weather = weather
        self.weatherArea = weatherArea
    }

    /// Reads everything again, so the screen follows what the log sheet saved.
    public func load() async {
        loads += 1
        let load = loads
        let result: State
        do {
            let record = try await CycleRecord.load(
                cycle: cycle, logs: logs, profiles: profiles,
                today: CalendarDay(now(), calendar: calendar), calendar: calendar
            )
            let heat = record?.isNaturalCycle == true ? await heatToday() : nil
            result = record.map { .ready(screen($0, heat: heat)) } ?? .trackingOff
        } catch is CancellationError {
            return
        } catch {
            result = .failed(L10n.text("Could not load your cycle log."))
        }
        // A slower, older load must not replace a newer one.
        guard load == loads, !Task.isCancelled else { return }
        state = result
    }

    private func screen(_ record: CycleRecord, heat: RunHeatContext.Tier?) -> Screen {
        let history = record.history(calendar: calendar)
        let natural = record.isNaturalCycle
        let referral = record.referral(calendar: calendar)
        let dates = CycleDateText(calendar: calendar, locale: locale)
        let estimate = natural && record.reading.isComplete
            ? CyclePhaseEstimator.estimate(
                on: record.today, events: history.cycleEvents, logs: history.logs,
                mode: record.profile.cycleTracking, calendar: calendar
            ) : nil
        let luteal = CycleLuteal(record, history: history, estimate: estimate, calendar: calendar)
        let todayLog = history.logs.last { $0.day == record.today }
        var urgent = referral.urgent.flatMap { urgentNotes($0) }
        if referral.urgent.contains(where: { isFromToggle($0) }) { urgent.append(breastfeedingNote) }
        // The estimator counts every length: with one the range leaves out, only an observed period is shown.
        let agrees = history.recent.allSatisfy(\.isUsable)
        // A phase placed by a test does not depend on the lengths, and waits like its note.
        let shown = estimate.flatMap { agrees || luteal.isFromTest || $0.phase == .menstrual ? $0 : nil }
            .flatMap { luteal.waits($0.phase) ? nil : $0 }
        // Spotting is bleeding too, though it is not a period day.
        let spotting = history.logs.filter { $0.flow == .spotting }.map(\.day)
        let lastBleeding = (history.events.map(\.day) + spotting).max()
        // An observed period is not something the test estimated.
        let shownPhase = shown.flatMap { phase($0, fromTest: luteal.isFromTest && $0.phase != .menstrual) }
        let upcoming = natural ? nextPeriod(record, history: history, dates: dates) : nil
        return Screen(
            mode: record.profile.cycleTracking,
            showsFirstUse: record.reading.isComplete
                && (record.profile.cycleTracking == .hormonalContraception || (natural && history.events.isEmpty)),
            cycleDay: estimate?.cycleDay,
            phase: shownPhase,
            lutealNote: luteal.note(dates),
            showsPhaseGuide: natural && urgent.isEmpty,
            fertile: CycleFertility(record, history: history, dates: dates, calendar: calendar),
            nextPeriod: upcoming,
            lastBleeding: record.reading.isComplete
                ? lastBleeding.map { L10n.format("Last bleeding: {1}", dates($0)) } : nil,
            todaySymptoms: symptoms(todayLog?.symptoms),
            notice: notice(record),
            urgentTitle: urgent.isEmpty ? nil : L10n.text("Seek care now"),
            urgent: urgent,
            discussionTitle: referral.discussion.isEmpty ? nil : L10n.text("Worth discussing with a doctor"),
            discussion: referral.discussion.map { discussionNote($0) },
            missedLogQuestions: missedLogQuestions(record, history: history, dates: dates),
            practicalNotes: urgent.isEmpty
                ? practicalNotes(
                    record, history: history,
                    context: NoteContext(phase: shownPhase?.phase, nextPeriod: upcoming, heat: heat, dates: dates)
                ) : []
        )
    }

    private func phase(_ estimate: CyclePhaseEstimate, fromTest: Bool) -> Phase? {
        let name: String
        switch estimate.phase {
        case .menstrual: name = L10n.text("Menstrual period")
        case .follicular: name = L10n.text("Before ovulation")
        case .luteal: name = L10n.text("Early luteal")
        case .lateLuteal: name = L10n.text("Days before the period")
        case .ovulatory, .unknown: return nil
        }
        let caveats = estimate.reasons.compactMap { reason -> String? in
            switch reason {
            case .fewCycles:
                fromTest ? nil : L10n.text("Based on a 28-day cycle until two complete cycles are logged.")
            case .irregularCycles: L10n.text("Your recent cycles vary, so this is a rough estimate.")
            case .overdue: nil
            }
        }
        return Phase(
            phase: estimate.phase, name: name,
            method: fromTest
                ? L10n.text("Estimated from your logged LH test.")
                : L10n.text("Estimated by counting from your period dates."),
            caveats: caveats, isFromLHTest: fromTest
        )
    }

    private func nextPeriod(_ record: CycleRecord, history: CycleHistory, dates: CycleDateText) -> NextPeriod? {
        let forecast = NextPeriodPrediction.predict(
            history: history, birthYear: record.profile.birthYear, mode: record.profile.cycleTracking,
            pregnancyOrBreastfeeding: record.profile.isPregnantOrBreastfeeding, calendar: calendar
        )
        switch forecast.result {
        case .range(let range):
            return .range(
                range.dates,
                text: L10n.format(
                    "Next period: between {1} and {2}", dates(range.dates.lowerBound), dates(range.dates.upperBound)
                ),
                evidence: L10n.format("Evidence: {1}", range.evidence.level.displayName)
            )
        case .late:
            return .late(
                title: L10n.text("Your period is later than the estimate"),
                advice: lateAdvice
            )
        case .unavailable(.noCompleteCycle):
            return .unavailable(L10n.text("A date range appears after one complete cycle."))
        case .unavailable(.fromAge50):
            return .unavailable(L10n.text("No date range is estimated from age 50."))
        case .unavailable(.incompleteData), .unavailable(.notNaturalCycle):
            // The notice says why.
            return nil
        }
    }

    /// The urgent symptoms are said whether or not a test is taken.
    private var lateAdvice: String {
        let urgent = L10n.text(
            "Seek care now for severe abdominal pain, fainting or severe dizziness, or pain at the tip of the shoulder."
        )
        return [L10n.text("If you could be pregnant, consider a test."), urgent].joined(separator: " ")
    }

    private func notice(_ record: CycleRecord) -> String? {
        if !record.reading.isComplete {
            return L10n.text("Apple Health could not be read, so nothing is estimated from your periods.")
        }
        if record.profile.cycleTracking == .hormonalContraception {
            return L10n.text("On hormonal contraception only bleeding and symptoms are shown.")
        }
        return record.isNaturalCycle ? nil : L10n.text("Cycle estimates are paused for your current situation.")
    }

    private func symptoms(_ symptoms: CycleSymptoms?) -> [String] {
        guard let symptoms else { return [] }
        let severities = CycleSymptomText.severities
        return CycleLogModel.Symptom.allCases.compactMap { symptom in
            guard let value = symptoms[keyPath: symptom.keyPath], value > 0, severities.indices.contains(value)
            else { return nil }
            return L10n.format("{1}: {2}", symptom.name, severities[value])
        }
    }

    private var urgentEvidence: String {
        L10n.format("Evidence: {1}", CycleReferral.evidence.level.displayName)
    }

    /// Added once, whatever the number of notes that come from the toggle.
    private var breastfeedingNote: Note {
        Note(
            text: L10n.text(
                "If you are breastfeeding and not pregnant, set your situation to Postpartum or breastfeeding."
            ),
            evidence: urgentEvidence
        )
    }

    private func isFromToggle(_ urgent: CycleReferral.Urgent) -> Bool {
        switch urgent {
        case .bleedingInPregnancy(true), .faintOrPainInPregnancy(true): true
        default: false
        }
    }

    private func urgentNotes(_ urgent: CycleReferral.Urgent) -> [Note] {
        let text = switch urgent {
        case .soakingHourly: L10n.text("You logged soaking a pad or tampon every hour for several hours.")
        case .faintWithHeavyBleeding: L10n.text("You logged fainting or dizziness with heavy bleeding.")
        case .bleedingInPregnancy(false): L10n.text("Bleeding was recorded during pregnancy.")
        case .bleedingInPregnancy(true):
            L10n.text("Bleeding was recorded while pregnancy or breastfeeding is on.")
        case .faintOrPainInPregnancy(false):
            L10n.text("You logged fainting, dizziness or strong pain during pregnancy.")
        case .faintOrPainInPregnancy(true):
            L10n.text("You logged fainting, dizziness or strong pain while pregnancy or breastfeeding is on.")
        }
        return [Note(text: text, evidence: urgentEvidence)]
    }

    private func discussionNote(_ discussion: CycleReferral.Discussion) -> Note {
        let text = switch discussion {
        case .longBleeding:
            L10n.format("Bleeding lasted more than {1} days in a row.", CycleReferral.maximumBleedingDays)
        case .bleedingBetweenPeriods: L10n.text("You logged spotting between periods.")
        case .bleedingBetweenPeriodsOnContraception:
            L10n.text("You logged repeated or new spotting on hormonal contraception.")
        case .bleedingAfterAYear: L10n.text("Bleeding was recorded after a year without a period.")
        case .heavyBleedingSigns: L10n.text("You logged more than one sign of heavy bleeding.")
        case .painStopsActivities: L10n.text("You logged pain that stops daily activities.")
        case .shortCycles:
            L10n.format("Your latest two cycles were shorter than {1} days.", CycleReferral.shortCycleDays)
        case .redFlag(.absentPeriods): L10n.text("Periods absent for several months in confirmed records.")
        case .redFlag(.fewerThanFivePeriods): L10n.text("Fewer than five periods in a year of confirmed records.")
        case .redFlag(.repeatedLongCycles): L10n.text("Repeated cycles longer than 35 days.")
        }
        return Note(text: text, evidence: L10n.format("Evidence: {1}", discussion.evidence.level.displayName))
    }
}
