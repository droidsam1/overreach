extension AthleteProfile {
    /// The pregnancy-or-breastfeeding toggle pauses the cycle rules whatever the tracking mode (S4);
    /// `CycleReferral` reads it only in a natural cycle, where it is shown (S8).
    public var isPregnantOrBreastfeeding: Bool { fuellingContext?.pregnancyOrBreastfeeding == true }

    /// A natural cycle that is not paused: the only case where the cycle is read as context for recovery.
    public var tracksNaturalCycle: Bool { usesCyclePhase && !isPregnantOrBreastfeeding }

    /// An off-mode pause can have an unknown cause in older profiles.
    public var mayAskContraceptionStop: Bool {
        guard !isPregnantOrBreastfeeding else { return false }
        return cycleTracking == .hormonalContraception
            || (cycleTracking == .off && cyclePausePending && contraceptionPausePending != false)
    }

    /// Records a pause, and ends it (S4). Every writer of the tracking mode or the toggle calls this inside its
    /// update, before the change (so a mode stored earlier counts) and after it. Cycle events before
    /// `cyclePausedUntil` are ignored by every consumer.
    ///
    /// The pregnancy and postpartum modes also clear `noPeriodForAYear`: that answer no longer describes her. The
    /// toggle does not here, because it can be left on where it is not shown; turning it on clears the answer.
    public mutating func applyCyclePause(today: CalendarDay, contraceptionStopped: CalendarDay? = nil) {
        if cycleTracking == .pregnancy || cycleTracking == .postpartum {
            noPeriodForAYear = nil
        }
        let pausingModes: Set<CycleTrackingMode> = [.pregnancy, .postpartum, .hormonalContraception, .menopause]
        if cycleTracking == .hormonalContraception {
            contraceptionPausePending = true
            contraceptionStopDay = nil
        } else if isPregnantOrBreastfeeding || [.pregnancy, .postpartum, .menopause].contains(cycleTracking) {
            contraceptionPausePending = false
            contraceptionStopDay = nil
        }
        if isPregnantOrBreastfeeding || pausingModes.contains(cycleTracking) {
            cyclePausePending = true
        } else if cycleTracking == .naturalCycle && cyclePausePending {
            let lower = cyclePausedUntil
            let stop = (contraceptionPausePending == true || contraceptionPausePending == nil)
                ? contraceptionStopped.flatMap { candidate in
                    candidate <= today && (lower.map { candidate >= $0 } ?? true) ? candidate : nil
                }
                : nil
            cyclePausedUntil = stop ?? today
            contraceptionStopDay = stop
            contraceptionPausePending = false
            cyclePausePending = false
        }
    }
}
