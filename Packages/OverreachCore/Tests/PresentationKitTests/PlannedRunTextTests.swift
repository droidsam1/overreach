import Domain
import Foundation
import PresentationKit
import Testing

@Suite("Planned run text")
struct PlannedRunTextTests {
    private let format = Format(locale: Locale(identifier: "en_US"))
    private let day = CalendarDay(year: 2027, month: 1, day: 5)

    @Test func runWalkShowsItsStructureAndOptionalRunsSaySo() {
        let structure = PlannedRun.Structure(warmUpMinutes: 5, coolDownMinutes: 5, workSeconds: 120, recovery: .walk)
        let run = PlannedRun(
            day: day, purpose: .intervals, durationMinutes: 30,
            prescription: .init(repetitions: 6, recoverySeconds: 60, intensityBasis: nil, intensityTarget: nil,
                                structure: structure),
            isOptional: true
        )
        #expect(run.displayName(format: format)
            == "Intervals · 30 min · 5 min warm-up · 6 × 2:00, 1:00 walk · 5 min cool-down · Optional")
    }

    @Test func intervalsByDistanceAndPlainRunsKeepTheirShortTitle() {
        let prescription = PlannedRun.Prescription(
            repetitions: 4, recoverySeconds: nil, intensityBasis: nil, intensityTarget: nil,
            structure: .init(workMeters: 400, recoveryMeters: 200, recovery: .jog)
        )
        #expect(prescription.structureText(format: format) == "4 × 400 m, 200 m jog")
        #expect(PlannedRun(day: day, purpose: .easy, durationMinutes: 20).displayName(format: format)
            == "Easy run · 20 min")
        // Without repetitions there are no interval lengths.
        let loose = PlannedRun.Prescription(
            repetitions: nil, recoverySeconds: nil, intensityBasis: nil, intensityTarget: nil,
            structure: .init(warmUpMinutes: 10, workSeconds: 60)
        )
        #expect(loose.structure == PlannedRun.Structure(warmUpMinutes: 10))
    }
}
