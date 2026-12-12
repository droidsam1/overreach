@testable import DesignSystem
import Testing

/// The visual language of the week strip (`docs/design/today-visual.md`): filled = done, outline = planned, and the
/// symbol and colour name the activity. Two meanings never share one look.
@Suite("Week day circles")
struct WeekDayKindTests {
    private struct Look: Hashable {
        let symbol: String?
        let color: String
        let filled: Bool
        let dashed: Bool
    }

    @Test func everyKindLooksDifferent() {
        let looks = WeekDayKind.allCases.map {
            Look(symbol: $0.symbolName, color: String(describing: $0.color), filled: $0.isFilled, dashed: $0.isOptional)
        }
        #expect(Set(looks).count == WeekDayKind.allCases.count)
    }

    @Test func plannedAndDoneShareTheActivitySymbolAndColour() {
        #expect(WeekDayKind.plannedStrength.symbolName == WeekDayKind.strengthDone.symbolName)
        #expect(WeekDayKind.plannedRun.symbolName == WeekDayKind.runDone.symbolName)
        #expect(WeekDayKind.plannedStrength.color == WeekDayKind.strengthDone.color)
        #expect(WeekDayKind.plannedRun.color == WeekDayKind.runDone.color)
        #expect(!WeekDayKind.plannedRun.isFilled && WeekDayKind.runDone.isFilled)
        #expect(WeekDayKind.plannedOptionalRun.isOptional)
        #expect(WeekDayKind.plannedOptionalRun.symbolName == WeekDayKind.plannedRun.symbolName)
    }

    @Test func todayKeepsTheDayKind() {
        #expect(WeekDayKind(.plannedRun, isToday: true) == .plannedRun)
        #expect(WeekDayKind(.plannedOptionalRun, isToday: true) == .plannedOptionalRun)
    }

    @Test func strengthAndRunNeverShareASymbolOrColour() {
        #expect(WeekDayKind.plannedStrength.symbolName != WeekDayKind.plannedRun.symbolName)
        #expect(WeekDayKind.plannedStrength.color != WeekDayKind.plannedRun.color)
    }
}
