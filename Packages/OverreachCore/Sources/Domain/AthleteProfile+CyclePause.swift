extension AthleteProfile {
    /// The pregnancy-or-breastfeeding toggle pauses the cycle rules whatever the tracking mode (S4).
    public var isPregnantOrBreastfeeding: Bool { fuellingContext?.pregnancyOrBreastfeeding == true }

    /// Records a pause, and ends it (S4). Every writer of the tracking mode or the toggle calls this inside its
    /// update, before the change (so a mode stored earlier counts) and after it. Cycle events before
    /// `cyclePausedUntil` are ignored by every consumer.
    public mutating func applyCyclePause(today: CalendarDay) {
        let pausingModes: Set<CycleTrackingMode> = [.pregnancy, .postpartum, .hormonalContraception, .menopause]
        if isPregnantOrBreastfeeding || pausingModes.contains(cycleTracking) {
            cyclePausePending = true
        } else if cycleTracking == .naturalCycle && cyclePausePending {
            cyclePausedUntil = today
            cyclePausePending = false
        }
    }
}
