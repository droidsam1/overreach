import Domain
import Foundation
import Observation
import PresentationKit

@MainActor
@Observable
public final class TrainingProfileModel {
    private let profiles: any ProfileRepository
    private var original: AthleteProfile?
    public private(set) var errorMessage: String?
    public private(set) var isSaving = false

    public var goalKind: TrainingGoal.Kind?
    public var sex: BiologicalSex? {
        didSet {
            if sex != oldValue && sex == .male { cycleTracking = .off }
        }
    }
    public var birthYear: Int?
    public var cycleTracking: CycleTrackingMode = .off
    public var noPeriodForAYear: Bool?
    public var knowsContraceptionStop = false
    public var contraceptionStop = Date()
    public var stopDateRange: ClosedRange<Date> {
        let end = today().startDate(in: .current)
        let start = original?.cyclePausedUntil?.startDate(in: .current) ?? .distantPast
        return min(start, end)...end
    }
    public var asksContraceptionStop: Bool {
        guard showsCycleTracking, cycleTracking == .naturalCycle, let original,
              ![CycleTrackingMode.pregnancy, .postpartum, .menopause].contains(original.cycleTracking),
              !original.isPregnantOrBreastfeeding else { return false }
        return original.cycleTracking == .hormonalContraception || original.cyclePausePending
    }
    public var walkingRoutine = WalkingRoutine()
    public private(set) var wearables: Set<Wearable> = []

    public let goalOptions = TrainingGoal.Kind.allCases.map { Option(value: $0, name: $0.displayName) }
    public let sexOptions = BiologicalSex.allCases.map { Option(value: $0, name: $0.displayName) }
    public let cycleOptions = CycleTrackingMode.allCases.map { Option(value: $0, name: $0.displayName) }

    private let currentYear: Int
    private let today: @Sendable () -> CalendarDay

    public init(
        profiles: any ProfileRepository, currentYear: Int = CalendarDay(Date()).year,
        today: @escaping @Sendable () -> CalendarDay = { CalendarDay(Date()) }
    ) {
        self.profiles = profiles
        self.currentYear = currentYear
        self.today = today
    }

    /// The last hundred years, newest first, plus a stored year outside them so it stays selected.
    public var birthYearOptions: [Int] {
        let years = Array(((currentYear - 100)...currentYear).reversed())
        guard let stored = original?.birthYear, !years.contains(stored) else { return years }
        return years + [stored]
    }

    public var isLoaded: Bool { original != nil }
    public var canSave: Bool { isLoaded && !isSaving }
    public var showsCycleTracking: Bool { sex != .male }
    /// Asked with menopause, and in a natural cycle while the stored answer is yes, so it can be changed.
    public var asksAboutLastPeriod: Bool {
        showsCycleTracking
            && (cycleTracking == .menopause
                || (cycleTracking == .naturalCycle && original?.noPeriodForAYear == true))
    }
    public var showsWalkDetails: Bool { walkingRoutine.hasDog || (walkingRoutine.usualWalksPerDay ?? 0) > 0 }

    public var walkOptions: [Int] {
        let options = Array(0...5)
        guard let count = original?.walkingRoutine.usualWalksPerDay, !options.contains(count) else { return options }
        return options + [count]
    }

    public var dogName: String {
        get { walkingRoutine.dogName ?? "" }
        set { walkingRoutine.dogName = newValue }
    }

    public func isSelected(_ wearable: Wearable) -> Bool { wearables.contains(wearable) }

    public func setWearable(_ wearable: Wearable, isSelected: Bool) {
        if isSelected {
            wearables.insert(wearable)
        } else {
            wearables.remove(wearable)
        }
    }

    public func load() async {
        guard !isLoaded else { return }
        do {
            let stored = try await profiles.profile()
            guard !Task.isCancelled else { return }
            original = stored
            goalKind = stored.goal?.kind
            sex = stored.sex
            birthYear = stored.birthYear
            cycleTracking = stored.cycleTracking
            noPeriodForAYear = stored.noPeriodForAYear
            walkingRoutine = stored.walkingRoutine
            wearables = stored.wearables
            errorMessage = nil
        } catch {
            errorMessage = L10n.text("Could not load your profile.")
        }
    }

    /// Applies edits to the current profile so plan details and other settings written meanwhile are preserved.
    public func save() async -> Bool {
        guard let original, !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            let (goalKind, sex, cycleTracking, wearables) = (goalKind, sex, cycleTracking, wearables)
            let (walking, showsCycle) = (walkingRoutine, showsCycleTracking)
            let (noPeriodForAYear, birthYear) = (noPeriodForAYear, birthYear)
            let day = today()
            let stop = asksContraceptionStop && knowsContraceptionStop ? CalendarDay(contraceptionStop) : nil
            try await profiles.updateProfile { updated in
                updated.applyCyclePause(today: day)
                if let goalKind, goalKind != original.goal?.kind {
                    var goal = updated.goal ?? TrainingGoal(kind: goalKind)
                    goal.kind = goalKind
                    updated.goal = goal
                }
                if sex != original.sex { updated.sex = sex }
                if birthYear != original.birthYear { updated.birthYear = birthYear }
                if cycleTracking != original.cycleTracking || (sex != original.sex && !showsCycle) {
                    updated.cycleTracking = cycleTracking
                }
                if noPeriodForAYear != original.noPeriodForAYear { updated.noPeriodForAYear = noPeriodForAYear }
                if wearables != original.wearables { updated.wearables = wearables }
                Self.applyWalkingChanges(walking, from: original.walkingRoutine, to: &updated.walkingRoutine)
                updated.applyCyclePause(today: day, contraceptionStopped: stop)
            }
            errorMessage = nil
            return true
        } catch {
            errorMessage = L10n.text("Could not save your profile. Try again.")
            return false
        }
    }

    private nonisolated static func applyWalkingChanges(
        _ walkingRoutine: WalkingRoutine, from original: WalkingRoutine, to updated: inout WalkingRoutine
    ) {
        guard walkingRoutine != original else { return }
        if walkingRoutine.hasDog != original.hasDog { updated.hasDog = walkingRoutine.hasDog }
        if walkingRoutine.dogName != original.dogName || !updated.hasDog {
            let trimmedName = (walkingRoutine.dogName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            updated.dogName = updated.hasDog && !trimmedName.isEmpty ? trimmedName : nil
        }
        if walkingRoutine.usualWalksPerDay != original.usualWalksPerDay {
            updated.usualWalksPerDay = walkingRoutine.usualWalksPerDay
        }
        let showsDetails = updated.hasDog || (updated.usualWalksPerDay ?? 0) > 0
        if walkingRoutine.walksAreFixed != original.walksAreFixed || !showsDetails {
            updated.walksAreFixed = showsDetails && walkingRoutine.walksAreFixed
        }
        if walkingRoutine.canRunDuringWalks != original.canRunDuringWalks || !showsDetails {
            updated.canRunDuringWalks = showsDetails && walkingRoutine.canRunDuringWalks
        }
    }
}
