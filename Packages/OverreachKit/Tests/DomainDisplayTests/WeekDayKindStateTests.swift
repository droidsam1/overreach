import DesignSystem
import Domain
import DomainDisplay
import Testing

@Suite("Week day circles")
struct WeekDayKindStateTests {
    @Test func everyStateHasItsOwnCircleExceptTheOnesThatShareAnActivity() {
        let kinds = WeekDayState.allCases.map { WeekDayKind($0, isToday: false) }
        // Strength and run done together draw as strength; every other state is a different circle.
        #expect(Set(kinds).count == WeekDayState.allCases.count - 1)
    }

    @Test func aPlannedRunIsARunAndNeverStrength() {
        #expect(WeekDayKind(.plannedRun, isToday: false) == .plannedRun)
        #expect(WeekDayKind(.plannedStrength, isToday: false) == .plannedStrength)
        #expect(WeekDayKind(.runDone, isToday: false) == .runDone)
    }

    @Test func todayIsARingOnlyWhileTheDayIsOpen() {
        for state in WeekDayState.allCases {
            let kind = WeekDayKind(state, isToday: true)
            #expect((kind == .today) == state.isOpen)
            #expect(kind == .today || kind == WeekDayKind(state, isToday: false))
        }
    }
}
