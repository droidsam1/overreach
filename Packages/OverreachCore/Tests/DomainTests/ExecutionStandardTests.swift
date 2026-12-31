import Domain
import Foundation
import Testing

@Suite("Set execution standard storage")
struct ExecutionStandardTests {
    @Test func oldSetIsUnspecifiedAndExplicitAnswersRoundTrip() throws {
        let old = Data(#"{"id":"10000000-0000-0000-0000-000000000001","kind":"working","weightKg":100,"reps":5}"#.utf8)
        let decoded = try JSONDecoder().decode(WorkoutSet.self, from: old)
        #expect(decoded.differentExecutionStandard == nil)
        for answer in [true, false] {
            var set = decoded
            set.differentExecutionStandard = answer
            let session = StrengthSession(name: "Lower", startedAt: .now, entries: [
                ExerciseEntry(exerciseID: UUID(), sets: [set, decoded])
            ])
            let backup = BackupDocument(createdAt: .now, sessions: [session])
            let restored = try BackupCodec.decode(BackupCodec.encode(backup))
            #expect(restored.sessions == [session])
            #expect(restored.sessions[0].entries[0].sets[0].weightKg == 100)
            #expect(restored.sessions[0].entries[0].sets[0].reps == 5)
            #expect(restored.sessions[0].entries[0].sets[1].differentExecutionStandard == nil)
        }
    }
}
