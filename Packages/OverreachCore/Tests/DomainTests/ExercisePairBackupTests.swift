import Domain

import Foundation

import Testing

@Suite("Paired-set storage")
struct ExercisePairBackupTests {
    @Test func oldBackupsRemainSerialAndPairRestsRoundTrip() throws {
        for version in 1...6 {
            let data = Data("{\"formatVersion\":\(version),\"createdAt\":0}".utf8)
            let old = try BackupCodec.decode(data)
            #expect(old.formatVersion == BackupDocument.currentFormatVersion)
            #expect(old.routines.isEmpty)
        }
        let firstExercise = UUID(), secondExercise = UUID()
        let pair = ExercisePair(
            first: firstExercise, second: secondExercise, transitionSeconds: 45, roundSeconds: 150,
            firstRecoverySeconds: 180, secondRecoverySeconds: 120)
        let routine = Routine(name: "Accessories", exerciseIDs: [firstExercise, secondExercise], pairs: [pair])
        let session = StrengthSession(name: "Accessories", startedAt: Date(), entries: [
            ExerciseEntry(exerciseID: firstExercise, sets: []), ExerciseEntry(exerciseID: secondExercise, sets: []),
        ], pairs: [pair])
        #expect(Routine(from: session).pairs == [pair])
        let backup = BackupDocument(createdAt: Date(), sessions: [session], routines: [routine])
        #expect(try BackupCodec.decode(BackupCodec.encode(backup)) == backup)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(routine)) as? [String: Any])
        json.removeValue(forKey: "pairs")
        let old = try JSONDecoder().decode(Routine.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.pairs.isEmpty)
    }

    @Test func invalidPairsFailDecodingAndExplicitReorderBreaksAPair() throws {
        let firstExercise = UUID(), secondExercise = UUID(), thirdExercise = UUID()
        let pair = ExercisePair(
            first: firstExercise, second: secondExercise, roundSeconds: 120,
            firstRecoverySeconds: 120, secondRecoverySeconds: 120)
        var routine = Routine(
            name: "Accessories", exerciseIDs: [firstExercise, secondExercise, thirdExercise], pairs: [pair])
        let accepted = routine.setPairs([pair, pair])
        #expect(!accepted)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(routine)) as? [String: Any])
        json["exerciseIDs"] = [firstExercise.uuidString, thirdExercise.uuidString, secondExercise.uuidString]
        let invalid = try JSONSerialization.data(withJSONObject: json)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Routine.self, from: invalid) }
        routine.setExercises([firstExercise, thirdExercise, secondExercise])
        #expect(routine.pairs.isEmpty)
        #expect(routine.exerciseIDs == [firstExercise, thirdExercise, secondExercise])
    }
}
