extension AthleteProfile {
    /// The pregnancy-or-breastfeeding toggle pauses the cycle rules whatever the tracking mode (S4);
    /// `CycleReferral` reads it only in a natural cycle, where it is shown (S8).
    public var isPregnantOrBreastfeeding: Bool { fuellingContext?.pregnancyOrBreastfeeding == true }

    /// A natural cycle that is not paused: the only case where the cycle is read as context for recovery.
    public var tracksNaturalCycle: Bool { usesCyclePhase && !isPregnantOrBreastfeeding }

    /// Records a pause, and ends it (S4). Every writer of the tracking mode or the toggle calls this inside its
    /// update, before the change (so a mode stored earlier counts) and after it. Cycle events before
    /// `cyclePausedUntil` are ignored by every consumer.
    ///
    /// The pregnancy and postpartum modes also clear `noPeriodForAYear`: that answer no longer describes her. The
    /// toggle does not here, because it can be left on where it is not shown; turning it on clears the answer.
    public mutating func applyCyclePause(today: CalendarDay) {
        if cycleTracking == .pregnancy || cycleTracking == .postpartum {
            noPeriodForAYear = nil
        }
        let pausingModes: Set<CycleTrackingMode> = [.pregnancy, .postpartum, .hormonalContraception, .menopause]
        if isPregnantOrBreastfeeding || pausingModes.contains(cycleTracking) {
            cyclePausePending = true
        } else if cycleTracking == .naturalCycle && cyclePausePending {
            cyclePausedUntil = today
            cyclePausePending = false
        }
    }
}
