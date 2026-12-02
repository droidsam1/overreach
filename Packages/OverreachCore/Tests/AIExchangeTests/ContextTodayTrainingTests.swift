import Analytics
import Domain
import Foundation
import Testing
import TrainingServices

@testable import AIExchange

@Suite("Context pack: training done today")
struct ContextTodayTrainingTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func today(_ training: DayTraining?) -> ContextPack.Today {
        let record = TrainingRecord(sessions: [], exercises: [], settings: [:])
        return .init(DailyAssessment(record: record, profile: nil, checkIn: nil, now: now), training: training)
    }

    @Test func statesWhatWasTrainedAndTheLegs() {
        let training = today(DayTraining(hasStrength: true, lowerBody: .yesterdayHeavy)).training
        #expect(training == ContextPack.TodayTraining(DayTraining(hasStrength: true, lowerBody: .yesterdayHeavy)))
        #expect(training?.strength == true && training?.run == false)
        #expect(training?.lowerBody == "yesterdayHeavy")
    }

    @Test func carriesTheTimingTheAppComputed() throws {
        let training = try #require(
            today(DayTraining(daysSinceHeavyLegs: 3, daysSinceRun: 1, soreness: 2)).training
        )
        #expect(training.daysSinceHeavyLegs == 3 && training.daysSinceRun == 1 && training.soreness == 2)
        let json = try #require(String(data: JSONEncoder().encode(training), encoding: .utf8))
        #expect(json.contains("\"daysSinceHeavyLegs\":3") && json.contains("\"soreness\":2"))
    }

    @Test func readsABlockWrittenBeforeTheTimingExisted() throws {
        let old = Data(#"{"strength":true,"run":false,"lowerBody":"none"}"#.utf8)
        let training = try JSONDecoder().decode(ContextPack.TodayTraining.self, from: old)
        #expect(training.daysSinceHeavyLegs == nil && training.daysSinceRun == nil && training.soreness == nil)
    }

    @Test func omitsTheBlockWhenNothingWasRead() {
        #expect(today(nil).training == nil)
    }
}
