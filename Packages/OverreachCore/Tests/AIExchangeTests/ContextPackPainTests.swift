import AIExchange
import Analytics
import Domain
import Foundation
import Testing
import TrainingServices

@Suite("AI context pack: localized pain")
struct ContextPackPainTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        return calendar
    }()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private var day: CalendarDay { CalendarDay(now, calendar: calendar) }

    private func json(_ input: ContextInput) throws -> [String: Any] {
        let pack = ContextPackBuilder.build(
            input, period: day.adding(days: -27, calendar: calendar)...day, now: now, calendar: calendar
        )
        return try #require(JSONSerialization.jsonObject(with: ContextMessage.json(pack)) as? [String: Any])
    }

    @Test func checkInsExportTheBlockWithRawValues() throws {
        var pain = LocalizedPain(
            zone: .shinCalfAchilles, side: .left, extent: .focal, quality: .sharp, onset: .gradual,
            severityDuringActivity: 4, settledOvernight: false, morningStiffness: true, limitsMovement: false,
            worseThanYesterday: true
        )
        pain.redFlagSet = [.pointOnBone]
        let object = try json(ContextInput(checkIns: [CheckIn(day: day, soreness: 2, localizedPain: pain)]))
        let rows = try #require(object["checkIns"] as? [[String: Any]])
        let exported = try #require(rows.first?["localizedPain"] as? [String: Any])
        #expect(exported["zone"] as? String == "shinCalfAchilles")
        #expect(exported["side"] as? String == "left")
        #expect(exported["extent"] as? String == "focal")
        #expect(exported["quality"] as? String == "sharp")
        #expect(exported["onset"] as? String == "gradual")
        #expect(exported["severityDuringActivity"] as? Int == 4)
        #expect(exported["settledOvernight"] as? Bool == false)
        #expect(exported["morningStiffness"] as? Bool == true)
        #expect(exported["redFlags"] as? [String] == ["pointOnBone"])
    }

    @Test func checkInsWithoutPainOmitTheField() throws {
        let object = try json(ContextInput(checkIns: [CheckIn(day: day, energy: 3)]))
        let rows = try #require(object["checkIns"] as? [[String: Any]])
        #expect(rows.first?["localizedPain"] == nil)
    }

    @Test func todayExportsThePainGuidance() throws {
        var pain = LocalizedPain(zone: .knee, extent: .focal, quality: .sharp, limitsMovement: true)
        pain.settledOvernight = true
        let checkIn = CheckIn(day: day, localizedPain: pain)
        let guidance = LocalizedPainGuidance.evaluate(today: checkIn, history: [], calendar: calendar)
        let assessment = DailyAssessment(
            record: TrainingRecord(sessions: [], exercises: [], settings: [:]), profile: nil, checkIn: checkIn, now: now
        )
        let object = try json(ContextInput(today: .init(assessment, painGuidance: guidance)))
        let today = try #require(object["today"] as? [String: Any])
        let exported = try #require(today["painGuidance"] as? [String: Any])
        #expect(exported["level"] as? String == "modifyAndSeeClinician")
        #expect(exported["zone"] as? String == "knee")
        #expect(exported["episodeDays"] as? Int == 1)
        #expect(exported["recentReports"] as? Int == 1)
        #expect(exported["pausesRunning"] as? Bool == true)
        #expect(exported["needsCareToday"] as? Bool == false)
        #expect(exported["evidenceKey"] as? String == "localized-pain-guidance")
    }

    @Test func todayOmitsGuidanceWithoutAReport() throws {
        let assessment = DailyAssessment(
            record: TrainingRecord(sessions: [], exercises: [], settings: [:]), profile: nil, checkIn: nil, now: now
        )
        let object = try json(ContextInput(today: .init(assessment)))
        let today = try #require(object["today"] as? [String: Any])
        #expect(today["painGuidance"] == nil)
    }

    @Test func runPainIsDroppedWithoutThePersonalGroup() throws {
        let run = RunActivity(
            id: "g1", source: .garmin, startedAt: now.addingTimeInterval(-86_400), durationSeconds: 2_400,
            distanceMeters: 5_000
        )
        var report = RunPainReport(run)
        report.answer(during: 4, after: 2, settledByMorning: true)
        var goal = TrainingGoal(kind: .hybrid)
        goal.record(report)
        let pack = ContextPackBuilder.build(
            ContextInput(profile: AthleteProfile(goal: goal), runs: [run]),
            period: day.adding(days: -27, calendar: calendar)...day, now: now, calendar: calendar
        )
        #expect(pack.runs.first?.pain?.severityDuring == 4)
        let others = Set(ContextMetricGroup.allCases).subtracting([.personal])
        let withoutPersonal = pack.selectingMetrics(others, cycle: true)
        #expect(withoutPersonal.runs.first?.pain == nil)
        let withPersonal = pack.selectingMetrics(Set(ContextMetricGroup.allCases), cycle: true)
        #expect(withPersonal.runs.first?.pain?.severityDuring == 4)
    }

    @Test func runsCarryTheirPainAnswers() throws {
        let painful = RunActivity(
            id: "g1", source: .garmin, startedAt: now.addingTimeInterval(-86_400), durationSeconds: 2_400,
            distanceMeters: 5_000
        )
        let clean = RunActivity(
            id: "g2", source: .garmin, startedAt: now.addingTimeInterval(-3 * 86_400), durationSeconds: 2_400,
            distanceMeters: 5_000
        )
        var report = RunPainReport(painful)
        report.answer(during: 4, after: 2, settledByMorning: true)
        var goal = TrainingGoal(kind: .hybrid)
        goal.record(report)
        let object = try json(ContextInput(profile: AthleteProfile(goal: goal), runs: [clean, painful]))
        let runs = try #require(object["runs"] as? [[String: Any]])
        #expect(runs.first?["pain"] == nil)
        let pain = try #require(runs.last?["pain"] as? [String: Any])
        #expect(pain["severityDuring"] as? Int == 4)
        #expect(pain["severityAfter"] as? Int == 2)
        #expect(pain["settledByMorning"] as? Bool == true)
    }
}
