import Domain
import Foundation
import Testing
import TrainingServices

private actor PartialWorkoutStore: WorkoutRepository, UnreadableRecordReporting {
    let damage: UnreadableRecords
    let session: StrengthSession

    init(damage: UnreadableRecords, session: StrengthSession) {
        self.damage = damage
        self.session = session
    }

    func unreadableRecords() -> UnreadableRecords { damage }
    func sessions(from start: Date, to end: Date) -> [StrengthSession] { [session] }
    func save(_ session: StrengthSession) {}
    func deleteSession(id: UUID) {}
}

@Suite("Partial training records")
struct UnreadableRecordsTests {
    @Test func incompleteHistoryCannotDriveRecommendations() async {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let session = StrengthSession(
            name: "Legs", startedAt: now.addingTimeInterval(-3600), endedAt: now.addingTimeInterval(-1800)
        )
        for damage in [UnreadableRecords(), UnreadableRecords(sessions: 1), UnreadableRecords(exercises: 1),
                       UnreadableRecords(routines: 1)] {
            let store = PartialWorkoutStore(damage: damage, session: session)
            let loader = TrainingRecordLoader(
                sources: [], activity: [], checkIns: nil, workouts: store, exercises: nil,
                recordedStrength: nil, routines: nil, progression: nil, cycle: nil
            )
            let result = await loader.load(now: now, profile: nil)
            #expect(result.record.sessions == [session])
            #expect(result.sessionsFailed == (damage.sessions > 0))
            #expect(result.localReadFailed == (damage.total > 0))
            let complete = try? await store.completeSessions(from: .distantPast, to: now)
            #expect((complete == nil) == (damage.sessions > 0))
        }
    }
}
