import Domain

extension ReadinessRules {
    /// Adds today's logged symptoms (`cycle-symptoms`). Cramps and headache turn the day amber and never count
    /// towards red. Fatigue counts as low energy does (ADR-0020). Bloating changes nothing.
    ///
    /// - Returns: whether the symptoms give the day something to judge.
    static func addCycleSymptoms(
        _ symptoms: CycleSymptoms?, settings: Settings, checkIn: CheckIn?, to reasons: inout [ReadinessReason]
    ) -> Bool {
        guard let symptoms, CycleSymptomDays.meetsThreshold(symptoms) else { return false }
        if (symptoms.cramps ?? 0) >= CycleSymptomDays.threshold { reasons.append(.cycleCramps) }
        if (symptoms.headache ?? 0) >= CycleSymptomDays.threshold { reasons.append(.cycleHeadache) }
        if (symptoms.fatigue ?? 0) >= CycleSymptomDays.threshold, !reasons.contains(.unusualFatigue),
           checkIn?.energy.map({ $0 <= settings.lowEnergy }) != true {
            reasons.append(.unusualFatigue)
        }
        return true
    }
}
