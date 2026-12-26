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
        let missed: Bool
        let impliedRest: Bool
        let empty: Bool
    }

    @Test func everyKindLooksDifferent() {
        let looks = WeekDayKind.allCases.map {
            Look(
                symbol: $0.symbolName, color: String(describing: $0.color), filled: $0.isFilled, dashed: $0.isOptional,
                missed: $0.isMissed, impliedRest: $0.isImpliedRest, empty: $0.isEmpty
            )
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

    @Test(arguments: [
        (WeekDayKind.plannedStrength, Symbols.strength),
        (WeekDayKind.plannedRun, Symbols.run),
        (WeekDayKind.plannedOptionalRun, Symbols.run),
        (WeekDayKind.restLogged, Symbols.rest),
    ])
    func aRideDoesNotReplaceThePlanOrRestSymbol(kind: WeekDayKind, symbol: String) {
        let day = WeekDay(
            id: 1, initial: "M", kind: kind, accessibilityLabel: "",
            recordedActivitySymbols: [Symbols.cycling]
        )
        #expect(day.displaySymbols == [symbol, Symbols.cycling])
    }

    @Test func aRunBadgeKeepsTheRunOutOfTheCircle() {
        let day = WeekDay(
            id: 1, initial: "M", kind: .strengthDone, accessibilityLabel: "",
            recordedActivitySymbols: [Symbols.strength, Symbols.run], runBadge: .done
        )
        #expect(day.displaySymbols == [Symbols.strength])
    }

    @Test func strengthAndRunNeverShareASymbolOrColour() {
        #expect(WeekDayKind.plannedStrength.symbolName != WeekDayKind.plannedRun.symbolName)
        #expect(WeekDayKind.plannedStrength.color != WeekDayKind.plannedRun.color)
    }
}
