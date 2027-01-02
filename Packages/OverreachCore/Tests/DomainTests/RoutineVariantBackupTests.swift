import Domain
import Foundation
import Testing

@Suite("Routine variant persistence")
struct RoutineVariantBackupTests {
    @Test func oldWeeksInheritBaseAndEveryBackupVersionMigrates() throws {
        let oldWeek = Data(#"{"week":1,"setsMultiplier":0.6}"#.utf8)
        #expect(try JSONDecoder().decode(TrainingBlock.WeekAdjustment.self, from: oldWeek).routineVariants == nil)
        for version in 1..<BackupDocument.currentFormatVersion {
            let old = Data("{\"formatVersion\":\(version),\"createdAt\":0}".utf8)
            let restored = try BackupCodec.decode(old)
            #expect(restored.formatVersion == BackupDocument.currentFormatVersion)
            #expect(restored.sessions.isEmpty)
        }
    }

    @Test func roundTripsWithoutChangingHistoryOrBookings() throws {
        let routine = Routine(name: "Lower B", exerciseIDs: [UUID(), UUID()])
        let variant = TrainingBlock.RoutineVariant(
            routineID: routine.id, reason: .returnAfterBreak,
            exercises: [.init(exerciseID: routine.exerciseIDs[0], workingSets: 2, reps: 5, targetRPE: 6),
                        .init(exerciseID: routine.exerciseIDs[1], omitted: true)]
        )
        var profile = AthleteProfile()
        var goal = TrainingGoal(kind: .strength)
        let booking = PlannedStrength(day: .init(year: 2026, month: 12, day: 3), routineID: routine.id)
        goal.setStrengthSchedule([booking])
        profile.goal = goal
        profile.declaredBlocks = [.init(focus: .strength, start: .init(year: 2026, month: 12, day: 1),
                                        plannedWeeks: 2, isDeclared: true, routineIDs: [routine.id],
                                        weekAdjustments: [.init(week: 1, routineVariants: [variant])])]
        let session = StrengthSession(name: routine.name, startedAt: Date(timeIntervalSince1970: 100),
                                      entries: [], routineID: routine.id)
        let document = BackupDocument(createdAt: Date(), sessions: [session], profile: profile, routines: [routine])
        let restored = try BackupCodec.decode(BackupCodec.encode(document))
        #expect(restored == document)
        #expect(restored.sessions == [session])
        #expect(restored.routines == [routine])
        #expect(restored.profile.goal?.scheduledStrength == [booking])
    }
    @Test func reducedTrialMarkerSurvivesBackupAndOldRecordsStayUnknown() throws {
        var target = RecordedExerciseTarget(sets: [], unavailableSetIndices: [])
        target.isVolumeTrialReduction = true
        let entry = ExerciseEntry(exerciseID: UUID(), recordedStrengthTarget: target)
        let session = StrengthSession(name: "Trial", startedAt: .distantPast, entries: [entry])
        let document = BackupDocument(createdAt: .distantPast, sessions: [session])
        let restored = try BackupCodec.decode(BackupCodec.encode(document))
        #expect(restored.sessions.first?.entries.first?.recordedStrengthTarget?.isVolumeTrialReduction == true)
        target.isVolumeTrialReduction = nil
        var old = document
        old.formatVersion = 15
        old.sessions[0].entries[0].recordedStrengthTarget = target
        let migrated = try BackupCodec.decode(BackupCodec.encode(old))
        #expect(migrated.formatVersion == 16)
        #expect(migrated.sessions[0].entries[0].recordedStrengthTarget?.isVolumeTrialReduction == nil)
    }
}
