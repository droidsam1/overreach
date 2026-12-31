/// What today's logged symptoms change (`docs/design/cycle-implementation.md` S9).
public enum CycleSymptomDays {
    /// Heuristic (`cycle-symptoms`): from this severity (0…3) cramps, headache or fatigue change the advice.
    public static let threshold = 2

    public static func meetsThreshold(_ symptoms: CycleSymptoms?) -> Bool {
        guard let symptoms else { return false }
        return [symptoms.cramps, symptoms.headache, symptoms.fatigue].contains { ($0 ?? 0) >= threshold }
    }

    /// Days on which a missed target does not count towards a stall.
    public static func days(in logs: [CycleDayLog]) -> Set<CalendarDay> {
        Set(logs.filter { meetsThreshold($0.symptoms) }.map(\.day))
    }
}

extension AthleteProfile {
    /// Whether the app may read the cycle log at all (S1): tracking on, and not male.
    public var readsCycleData: Bool { cycleTracking != .off && sex != .male }
}

extension CycleLogRepository {
    /// The symptom days up to `today`; empty with tracking off or when the log cannot be read.
    public func symptomDays(for profile: AthleteProfile?, through today: CalendarDay) async -> Set<CalendarDay> {
        guard profile?.readsCycleData == true else { return [] }
        let logs = try? await cycleLogs(in: CalendarDay(year: 2000, month: 1, day: 1)...today)
        return CycleSymptomDays.days(in: logs ?? [])
    }
}
