import Domain
import Foundation
import Observation
import PresentationKit

/// The log sheet of one day: every answer is optional and one is enough to save.
@MainActor
@Observable
public final class CycleLogModel: Identifiable {
    public enum Symptom: CaseIterable, Sendable {
        case cramps, fatigue, headache, bloating

        public var name: String {
            switch self {
            case .cramps: CycleSymptomText.cramps
            case .fatigue: CycleSymptomText.fatigue
            case .headache: CycleSymptomText.headache
            case .bloating: CycleSymptomText.bloating
            }
        }

        var keyPath: WritableKeyPath<CycleSymptoms, Int?> {
            switch self {
            case .cramps: \.cramps
            case .fatigue: \.fatigue
            case .headache: \.headache
            case .bloating: \.bloating
            }
        }
    }

    public let day: CalendarDay
    /// The date, when the sheet is not necessarily about today.
    public let dayText: String?
    public var flow: LoggedFlow? {
        didSet {
            if !offersPeriodStart { isPeriodStart = false }
        }
    }
    public var isPeriodStart = false
    public private(set) var symptoms = CycleSymptoms()
    public var lhTest: LHTestResult?
    public private(set) var bleedingSigns: Set<BleedingSign> = []
    public var note = ""

    public private(set) var isLoaded = false
    public private(set) var isSaving = false
    /// The day already has stored answers from this sheet, so they can be deleted.
    public private(set) var hasStoredLog = false
    public private(set) var errorMessage: String?

    public let flowOptions = LoggedFlow.allCases.map { Option(value: $0, name: $0.displayName) }
    public let lhTestOptions = [LHTestResult.positive, .negative].map { Option(value: $0, name: $0.displayName) }
    public let signOptions = BleedingSign.allCases.map { Option(value: $0, name: $0.displayName) }
    public let severityOptions = CycleSymptomText.severities.enumerated().map { Option(value: $0, name: $1) }

    private let logs: any CycleLogRepository
    private let cycle: any CycleSource
    private let profiles: (any ProfileRepository)?

    /// - Parameter cycle: the merged source (`LoggedCycleSource`); `nil` reads the log alone.
    public init(
        day: CalendarDay, logs: any CycleLogRepository, cycle: (any CycleSource)? = nil,
        profiles: (any ProfileRepository)? = nil, dayText: String? = nil
    ) {
        self.profiles = profiles
        self.day = day
        self.cycle = cycle ?? LoggedCycleSource(health: nil, logs: logs)
        self.dayText = dayText
        self.logs = logs
    }

    /// A day with no bleeding or only spotting never starts a cycle.
    public var offersPeriodStart: Bool { flow != .noFlow && flow != .spotting }
    /// Taking back every stored answer is a change too.
    public var canSave: Bool { isLoaded && !isSaving && (hasAnswer || hasStoredLog) }
    public var canDelete: Bool { isLoaded && !isSaving && hasStoredLog }
    /// Other days can have logs, so an empty day offers it too.
    public var canDeleteAll: Bool { isLoaded && !isSaving }

    private var hasAnswer: Bool {
        flow != nil || isPeriodStart || symptoms != CycleSymptoms() || lhTest != nil || !bleedingSigns.isEmpty
            || !trimmedNote.isEmpty
    }

    private var trimmedNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    public func severity(of symptom: Symptom) -> Int? { symptoms[keyPath: symptom.keyPath] }

    /// `nil` takes the answer back.
    public func setSeverity(_ severity: Int?, of symptom: Symptom) {
        guard severity.map({ CycleSymptomText.severities.indices.contains($0) }) ?? true else { return }
        symptoms[keyPath: symptom.keyPath] = severity
    }

    public func isSelected(_ sign: BleedingSign) -> Bool { bleedingSigns.contains(sign) }

    public func setSign(_ sign: BleedingSign, isSelected: Bool) {
        if isSelected {
            bleedingSigns.insert(sign)
        } else {
            bleedingSigns.remove(sign)
        }
    }

    /// Loads once, so a second call never overwrites the draft. Nothing can be saved over an unread day.
    public func load() async {
        guard !isLoaded else { return }
        do {
            let stored = try await storedLog()
            guard !Task.isCancelled, !isLoaded else { return }
            if let stored {
                flow = stored.flow
                isPeriodStart = stored.isPeriodStart
                symptoms = stored.symptoms ?? CycleSymptoms()
                lhTest = stored.lhTest
                bleedingSigns = stored.bleedingSigns ?? []
                note = stored.note ?? ""
                hasStoredLog = hasAnswer
            }
            isLoaded = true
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            errorMessage = L10n.text("Could not load this day's cycle log.")
        }
    }

    /// Returns whether it was saved. A failure keeps the draft.
    public func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            let profile: AthleteProfile?
            let canReadProfile: Bool
            if let profiles {
                profile = try? await profiles.profile()
                canReadProfile = profile != nil
            } else {
                profile = nil
                canReadProfile = true
            }
            let startsBefore = canReadProfile
                ? await MissedLogAnswer.starts(around: day, cycle: cycle, profile: profile) : nil
            try await writeDraft()
            if let startsBefore {
                await MissedLogAnswer.reopen(
                    after: day, startsBefore: startsBefore, cycle: cycle, logs: logs, profile: profile
                )
            }
            hasStoredLog = hasAnswer
            errorMessage = nil
            return true
        } catch {
            errorMessage = L10n.text("Could not save this day's cycle log. Try again.")
            return false
        }
    }

    /// Deletes what this sheet shows and clears the draft. Answers given on other screens stay.
    public func delete() async -> Bool {
        guard canDelete else { return false }
        isSaving = true
        defer { isSaving = false }
        let draft = (flow, isPeriodStart, symptoms, lhTest, bleedingSigns, note)
        clear()
        do {
            try await writeDraft()
            hasStoredLog = false
            errorMessage = nil
            return true
        } catch {
            (flow, isPeriodStart, symptoms, lhTest, bleedingSigns, note) = draft
            errorMessage = L10n.text("Could not delete this day's cycle log. Try again.")
            return false
        }
    }

    /// Deletes the logs of every day, whoever wrote them, and nothing else. The view confirms first.
    public func deleteAll() async -> Bool {
        guard canDeleteAll else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await logs.deleteAllCycleLogs()
            clear()
            hasStoredLog = false
            errorMessage = nil
            return true
        } catch {
            errorMessage = L10n.text("Could not delete your cycle data. Try again.")
            return false
        }
    }

    private func clear() {
        flow = nil
        isPeriodStart = false
        symptoms = CycleSymptoms()
        lhTest = nil
        bleedingSigns = []
        note = ""
    }

    private func writeDraft() async throws {
        // Read again: other screens write their own fields of the same day.
        var log = try await storedLog() ?? CycleDayLog(day: day)
        log.flow = flow
        log.isPeriodStart = isPeriodStart
        log.symptoms = symptoms == CycleSymptoms() ? nil : symptoms
        log.lhTest = lhTest
        log.bleedingSigns = bleedingSigns.isEmpty ? nil : bleedingSigns
        log.note = trimmedNote.isEmpty ? nil : trimmedNote
        if log == CycleDayLog(day: day) {
            try await logs.deleteCycleLog(on: day)
        } else {
            try await logs.save(log)
        }
    }

    private func storedLog() async throws -> CycleDayLog? {
        try await logs.cycleLogs(in: day...day).first
    }
}
