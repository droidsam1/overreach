import Domain
import Foundation
import Testing
@testable import TrendsPresentation

@Suite("Cycle screen")
@MainActor
struct CycleModelTests {
    private func screen(
        _ logs: [CycleDayLog] = [], profile: AthleteProfile = cycleProfile(), health: (any CycleSource)? = nil
    ) async throws -> CycleModel.Screen {
        let model = model(logs, profile: profile, health: health)
        await model.load()
        guard case .ready(let screen) = model.state else {
            throw CycleTestFailure()
        }
        return screen
    }

    private func model(_ logs: [CycleDayLog], profile: AthleteProfile, health: (any CycleSource)?) -> CycleModel {
        let store = CycleLogStore(logs)
        return CycleModel(
            cycle: LoggedCycleSource(health: health, logs: store), logs: store,
            profiles: CycleProfileStore(stored: profile), calendar: cycleCalendar,
            locale: Locale(identifier: "en_US"), now: { cycleToday.startDate(in: cycleCalendar) }
        )
    }

    @Test func theMainCardChangesOnlyForALoggedPositiveTest() async throws {
        let cycles = [periodStart(91), periodStart(63), periodStart(33), periodStart(4)]
        #expect(try await screen(cycles).fertile == nil)
        let fertile = try await screen(cycles + [CycleDayLog(day: cycleDay(0), lhTest: .positive)]).fertile
        #expect(fertile?.days == cycleDay(0)...cycleDay(-2))
        #expect(fertile?.title.hasPrefix("Likely fertile: ") == true)
        #expect(fertile?.warnings.contains("Days outside this window are not safe.") == true)
    }

    @Test func theLutealNoteWaitsUntilLikelyFertileHasEnded() async throws {
        let cycles = [periodStart(73), periodStart(45), periodStart(17)]
        let positive = { (ago: Int) in CycleDayLog(day: cycleDay(ago), lhTest: .positive) }
        let waiting = try await screen(cycles + [positive(2)])
        #expect(waiting.lutealNote == nil && waiting.phase == nil && waiting.fertile != nil)
        let after = try await screen(cycles + [positive(3)])
        #expect(after.lutealNote?.text == "Luteal phase probably since about Nov 20, 2026")
        #expect(after.lutealNote?.evidence.hasPrefix("Evidence: ") == true)
        #expect(after.phase?.phase == .luteal)
        #expect(after.phase?.method == "Estimated from your logged LH test.")
    }

    @Test func noLutealNoteWithoutAUsableTestOrANaturalCycle() async throws {
        let cycles = [periodStart(73), periodStart(45), periodStart(17)]
        let positive = CycleDayLog(day: cycleDay(5), lhTest: .positive)
        let misleading = [positive, CycleDayLog(day: cycleDay(4), lhTest: .negative),
                          CycleDayLog(day: cycleDay(3), lhTest: .positive)]
        #expect(try await screen(cycles).lutealNote == nil)
        #expect(try await screen(cycles + misleading).lutealNote == nil)
        for mode in [CycleTrackingMode.hormonalContraception, .menopause, .pregnancy, .postpartum] {
            #expect(try await screen(cycles + [positive], profile: cycleProfile(mode)).lutealNote == nil)
        }
    }

    @Test func anObservedPeriodIsNotEstimatedFromTheTest() async throws {
        let period = CycleDayLog(day: cycleToday, flow: .medium)
        let positive = CycleDayLog(day: cycleDay(1), lhTest: .positive)
        let model = model(
            [periodStart(58), periodStart(30), periodStart(2), positive, period], profile: cycleProfile(), health: nil
        )
        await model.load()
        guard case .ready(let screen) = model.state else { throw CycleTestFailure() }
        #expect(screen.phase?.phase == .menstrual)
        #expect(screen.phase?.method == "Estimated by counting from your period dates.")
        let guide = model.phaseGuideModel()
        #expect(guide?.estimateNote == "Today's estimated phase, counted from your period dates.")
    }

    @Test func noDataShowsNoEstimate() async throws {
        let screen = try await screen()
        #expect(screen.cycleDay == nil && screen.phase == nil && screen.lastBleeding == nil)
        #expect(screen.nextPeriod == .unavailable("A date range appears after one complete cycle."))
        #expect(screen.urgent.isEmpty && screen.discussion.isEmpty)
    }

    @Test func oneStartGivesACycleDayButNoRange() async throws {
        let screen = try await screen([periodStart(4)])
        #expect(screen.cycleDay == 5)
        #expect(screen.phase?.phase == .follicular)
        #expect(screen.phase?.caveats.count == 1)
        #expect(screen.nextPeriod == .unavailable("A date range appears after one complete cycle."))
    }

    @Test func oneCompleteCycleGivesARange() async throws {
        let screen = try await screen([periodStart(32), periodStart(4)])
        guard case .range(let dates, _, let evidence) = screen.nextPeriod else {
            Issue.record("No range: \(String(describing: screen.nextPeriod))")
            return
        }
        // S5: one 28-day length at age 29 is 18–38 days after the last start.
        #expect(dates == cycleDay(4 - 18)...cycleDay(4 - 38))
        #expect(evidence.hasPrefix("Evidence: "))
    }

    @Test func threeCyclesGiveTheSpecRange() async throws {
        let logs = [periodStart(91), periodStart(63), periodStart(33), periodStart(4)]
        let screen = try await screen(logs)
        guard case .range(let dates, _, _) = screen.nextPeriod else {
            Issue.record("No range")
            return
        }
        #expect(dates == cycleDay(4 - 23)...cycleDay(4 - 35))
        #expect(screen.phase?.caveats.isEmpty == true)
    }

    @Test func aPassedRangeIsLateWithoutANewDate() async throws {
        let screen = try await screen([periodStart(68), periodStart(40)])
        let advice = "If you could be pregnant, consider a test. "
            + "Seek care now for severe abdominal pain, fainting or severe dizziness, "
            + "or pain at the tip of the shoulder."
        #expect(screen.nextPeriod == .late(title: "Your period is later than the estimate", advice: advice))
        #expect(screen.phase == nil)
        #expect(screen.cycleDay == 41)
    }

    @Test func hormonalContraceptionShowsOnlyBleedingAndSymptoms() async throws {
        let today = CycleDayLog(day: cycleToday, symptoms: CycleSymptoms(cramps: 2, bloating: 0))
        let screen = try await screen(
            [periodStart(32), periodStart(4), today], profile: cycleProfile(.hormonalContraception)
        )
        #expect(screen.cycleDay == nil && screen.phase == nil && screen.nextPeriod == nil)
        #expect(screen.lastBleeding != nil)
        #expect(screen.todaySymptoms == ["Cramps: Moderate"])
        #expect(screen.notice == "On hormonal contraception only bleeding and symptoms are shown.")
    }

    @Test func spottingCountsAsTheLastBleeding() async throws {
        let spotting = CycleDayLog(day: cycleToday, flow: .spotting)
        let screen = try await screen([periodStart(40), spotting], profile: cycleProfile(.hormonalContraception))
        #expect(screen.lastBleeding == "Last bleeding: Nov 21, 2026")
    }

    @Test func urgentAndDiscussionNotesComeWithTheirEvidence() async throws {
        let today = CycleDayLog(day: cycleToday, bleedingSigns: [.soakingHourly, .largeClots, .flooding])
        let screen = try await screen([today])
        #expect(screen.urgent.map(\.text) == ["You logged soaking a pad or tampon every hour for several hours."])
        #expect(screen.discussion.map(\.text) == ["You logged more than one sign of heavy bleeding."])
        #expect((screen.urgent + screen.discussion).allSatisfy { $0.evidence.hasPrefix("Evidence: ") })
    }

    @Test func theToggleNoteTellsHowToSayBreastfeeding() async throws {
        var profile = cycleProfile()
        profile.fuellingContext = FuellingContextSettings()
        profile.fuellingContext?.pregnancyOrBreastfeeding = true
        let screen = try await screen([periodStart(0)], profile: profile)
        #expect(screen.urgent.count == 2)
        #expect(screen.urgentTitle == "Seek care now" && screen.discussionTitle == nil)
        #expect(screen.urgent.last?.text.hasPrefix("If you are breastfeeding") == true)
        #expect(screen.nextPeriod == nil)
    }

    @Test func aLeftOutLengthHidesTheEstimatedPhase() async throws {
        let screen = try await screen([periodStart(103), periodStart(75), periodStart(19)])
        #expect(screen.cycleDay == 20 && screen.phase == nil)
    }

    @Test func theBreastfeedingNoteAppearsOnce() async throws {
        var profile = cycleProfile()
        profile.fuellingContext = FuellingContextSettings()
        profile.fuellingContext?.pregnancyOrBreastfeeding = true
        let today = CycleDayLog(day: cycleToday, flow: .light, bleedingSigns: [.stopsActivities])
        let screen = try await screen([today], profile: profile)
        #expect(screen.urgent.count == 3)
        #expect(screen.urgent.filter { $0.text.hasPrefix("If you are breastfeeding") }.count == 1)
    }

    @Test func manualLoggingWorksWithoutAppleHealth() async throws {
        let screen = try await screen([periodStart(32), periodStart(4)], health: MissingHealth())
        #expect(screen.cycleDay == 5 && screen.notice == nil)
    }

    @Test func aFailedHealthReadConcludesNothing() async throws {
        let screen = try await screen([periodStart(68), periodStart(40)], health: BrokenHealth())
        #expect(screen.cycleDay == nil && screen.phase == nil && screen.nextPeriod == nil)
        #expect(screen.notice == "Apple Health could not be read, so nothing is estimated from your periods.")
    }

    @Test func trackingOffReadsNothing() async {
        let model = model([periodStart(4)], profile: cycleProfile(.off), health: nil)
        await model.load()
        #expect(model.state == .trackingOff)
    }
}
