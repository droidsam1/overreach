import Domain
import Foundation
import Persistence

extension AppContainer {
    static func uiTestingStore(
        exercises: [Exercise], sessions: [StrengthSession], profile: AthleteProfile, routines: [Routine]
    ) -> InMemoryStore {
        var profile = profile
        let cycleLogs = uiTestingCycleLogs(profile: &profile)
        return InMemoryStore(
            exercises: exercises, sessions: sessions, profile: profile, routines: routines, cycleLogs: cycleLogs
        )
    }

    /// Synthetic natural cycle for the cycle screens: more complete cycles than the chart shows, with one long
    /// enough to be left out, logged symptoms and a predicted range. Empty without `-ui-testing-cycle`.
    private static func uiTestingCycleLogs(profile: inout AthleteProfile) -> [CycleDayLog] {
        guard CommandLine.arguments.contains("-ui-testing-cycle") else { return [] }
        profile.cycleTracking = .naturalCycle
        let calendar = Calendar.current
        var start = CalendarDay(Date(), calendar: calendar).adding(days: -10, calendar: calendar)
        var logs: [CycleDayLog] = []
        // Latest first: the days from each earlier start to the one after it.
        for length in [0, 28, 29, 27, 30, 28, 48, 29, 28, 27, 29, 28, 30, 28] {
            start = start.adding(days: -length, calendar: calendar)
            for offset in 0..<4 {
                logs.append(CycleDayLog(
                    day: start.adding(days: offset, calendar: calendar), flow: .medium, isPeriodStart: offset == 0,
                    symptoms: offset == 0 ? CycleSymptoms(cramps: 2) : nil
                ))
            }
        }
        return logs
    }
}
