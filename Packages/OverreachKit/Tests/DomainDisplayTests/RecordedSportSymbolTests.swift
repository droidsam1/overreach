import DesignSystem
import Domain
import DomainDisplay
import Testing

struct RecordedSportSymbolTests {
    @Test func everyMarkerUsesItsSportSymbol() {
        let symbols: [RecordedSport: String] = [
            .strength: Symbols.strength, .running: Symbols.run,
            .cycling: Symbols.cycling, .swimming: Symbols.swimming
        ]
        for sport in RecordedSport.allCases {
            #expect(!sport.symbolName.isEmpty)
            #expect(sport.symbolName == symbols[sport])
        }
    }
}
