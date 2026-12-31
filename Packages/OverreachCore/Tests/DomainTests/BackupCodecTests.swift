import Domain
import Foundation
import Testing

@Suite("Backup codec")
struct BackupCodecTests {
    private func sampleDocument() -> BackupDocument {
        let custom = Exercise(name: "Zercher Squat", primaryMuscles: [.quadriceps], equipment: .barbell, isCustom: true)
        let session = StrengthSession(
            name: "Legs",
            startedAt: Date(timeIntervalSince1970: 1_790_000_123.456),
            endedAt: Date(timeIntervalSince1970: 1_790_003_000),
            entries: [ExerciseEntry(exerciseID: custom.id, sets: [WorkoutSet(weightKg: 100, reps: 5, rpe: 8)])],
            focus: .strength,
            rotationCap: .init(action: .capped, carryover: .notable, reason: .runCarryover, maximumRPE: 8)
        )
        return BackupDocument(
            createdAt: Date(timeIntervalSince1970: 1_790_010_000),
            appVersion: "0.1.0",
            sessions: [session],
            exercises: [custom],
            checkIns: [CheckIn(day: CalendarDay(year: 2026, month: 11, day: 16), energy: 4)],
            profile: AthleteProfile(sex: .male, goal: TrainingGoal(kind: .strength, priorityLifts: [custom.id])),
            progressionSettings: [ProgressionSettingsEntry(
                exerciseID: custom.id, settings: ProgressionSettings(incrementKg: 2.5, isMainLift: true, focus: .strength)
            )],
            routines: [Routine(name: "Legs", focus: .strength, exerciseIDs: [custom.id])]
        )
    }

    @Test func earlyStrengthDateSurvivesBackupAndIsAbsentFromOlderAssignments() throws {
        var document = sampleDocument()
        let day = CalendarDay(year: 2026, month: 12, day: 11)
        var goal = TrainingGoal(kind: .hybrid)
        let routine = UUID()
        goal.setStrengthSchedule([PlannedStrength(day: day, routineID: routine, originalDay: day.adding(days: 2))])
        document.profile.goal = goal
        #expect(try BackupCodec.decode(BackupCodec.encode(document)) == document)
        document.formatVersion = 9
        goal.setStrengthSchedule([PlannedStrength(day: day, routineID: routine)])
        document.profile.goal = goal
        let migrated = try BackupCodec.decode(BackupCodec.encode(document))
        #expect(migrated.profile.goal == goal)
        #expect(migrated.formatVersion == BackupDocument.currentFormatVersion)
    }

    @Test func roundTripsExactly() throws {
        let document = sampleDocument()
        let decoded = try BackupCodec.decode(BackupCodec.encode(document))
        #expect(decoded == document)
        #expect(decoded.summary.sessions == 1)
    }

    @Test func strengthMaintenanceRoundTripsAndOldBackupsHaveNoIntent() throws {
        var document = sampleDocument()
        let routine = try #require(document.routines.first)
        let exerciseID = try #require(routine.exerciseIDs.first)
        let start = CalendarDay(year: 2026, month: 12, day: 11)
        document.profile.strengthMaintenance = .init(
            start: start, end: start.adding(days: 13), review: start.adding(days: 7),
            priority: .running, exerciseIDs: [exerciseID], muscleGroups: [.quadriceps],
            doses: [.init(routineID: routine.id, exerciseID: exerciseID, originalSets: 3, sets: 2)]
        )
        var followUp = DeloadFollowUp(acceptedOn: start)
        followUp.record(.aboutTheSame, on: start.adding(days: 8))
        document.profile.deloads = [.init(start: start, days: 7, followUp: followUp)]
        #expect(try BackupCodec.decode(BackupCodec.encode(document)) == document)
        let original = try BackupCodec.decode(Data(BackupFormatV1Tests.fixture.utf8))
        #expect(original.profile.strengthMaintenance == nil)
    }

    @Test func deloadFollowUpRoundTripsWithoutPromptingForOldRecords() throws {
        var document = sampleDocument()
        let day = CalendarDay(year: 2026, month: 12, day: 1)
        var followUp = DeloadFollowUp(acceptedOn: day)
        followUp.record(.stillUnusuallyTired, on: day.adding(days: 8))
        followUp.record(.fresher, on: day.adding(days: 9))
        #expect(followUp.answer == .stillUnusuallyTired)
        document.profile.deloads = [.init(start: day, days: 7, forLifeStress: true, followUp: followUp)]
        #expect(try BackupCodec.decode(BackupCodec.encode(document)) == document)
        let oldRecord = Data(#"{"start":{"year":2026,"month":12,"day":1},"days":7}"#.utf8)
        #expect(try JSONDecoder().decode(DeloadRecord.self, from: oldRecord).followUp == nil)
        document.formatVersion = 5
        document.profile.deloads[0].followUp = nil
        let migrated = try BackupCodec.decode(BackupCodec.encode(document))
        #expect(migrated.formatVersion == BackupDocument.currentFormatVersion)
        #expect(migrated.profile.deloads[0].followUp == nil)
    }

    @Test func oldBackupsWithMissingSectionsStillLoad() throws {
        let minimal = Data(#"{"formatVersion": 1, "createdAt": 0}"#.utf8)
        let decoded = try BackupCodec.decode(minimal)
        #expect(decoded.sessions.isEmpty)
        #expect(decoded.profile == AthleteProfile())
        #expect(decoded.routines.isEmpty)
        #expect(decoded.garmin == nil)
    }

    @Test func stressSleepQualityAndDeviationCauseRoundTripAndOlderCheckInsStillDecode() throws {
        var document = sampleDocument()
        document.checkIns = [CheckIn(
            day: CalendarDay(year: 2026, month: 11, day: 17), energy: 3, stress: 4, sleepQuality: 2,
            deviationCause: .lateMeal
        )]
        #expect(try BackupCodec.decode(BackupCodec.encode(document)) == document)

        let old = Data(#"{"day":{"year":2026,"month":11,"day":16},"isSick":false,"energy":4}"#.utf8)
        let decoded = try JSONDecoder().decode(CheckIn.self, from: old)
        #expect(decoded.energy == 4)
        #expect(decoded.stress == nil && decoded.sleepQuality == nil && decoded.deviationCause == nil)
    }

    @Test func weightUnitRoundTripsAndOlderProfilesDefaultToKilograms() throws {
        var document = sampleDocument()
        document.profile.weightUnit = .pounds
        let decoded = try BackupCodec.decode(BackupCodec.encode(document))
        #expect(decoded.profile.weightUnit == .pounds)
        #expect(decoded.sessions.first?.entries.first?.sets.first?.weightKg == 100)

        let old = Data(#"{"formatVersion": 1, "createdAt": 0, "profile": {"cycleTracking": "off"}}"#.utf8)
        #expect(try BackupCodec.decode(old).profile.weightUnit == .kilograms)
    }

    @Test func bodyMassPreferencesRoundTrip() throws {
        var document = sampleDocument()
        document.profile.bodyMassTrendEnabled = true
        document.profile.intentionalWeightChangeUntil = CalendarDay(year: 2027, month: 1, day: 11)
        #expect(try BackupCodec.decode(BackupCodec.encode(document)) == document)
    }

    @Test(arguments: 1..<BackupDocument.currentFormatVersion)
    func olderProfilesDefaultToBodyMassTrendOff(version: Int) throws {
        let old = Data(#"{"formatVersion": \#(version), "createdAt": 0, "profile": {"bodyMassKg": 75}}"#.utf8)
        let decoded = try BackupCodec.decode(old)
        #expect(decoded.formatVersion == BackupDocument.currentFormatVersion)
        #expect(decoded.profile.bodyMassTrendEnabled == nil)
        #expect(decoded.profile.intentionalWeightChangeUntil == nil)
        #expect(decoded.profile.bodyMassKg == 75)
    }

    @Test func cycleLogsRoundTripAndOlderBackupsHaveNone() throws {
        var document = sampleDocument()
        #expect(document.cycleLogs == nil)
        document.cycleLogs = [CycleDayLog(
            day: CalendarDay(year: 2026, month: 12, day: 2), flow: .noFlow,
            symptoms: CycleSymptoms(headache: 1), bleedingSigns: [.flooding], longCycle: .missedLog
        )]
        #expect(try BackupCodec.decode(BackupCodec.encode(document)) == document)
        let old = Data(#"{"formatVersion": 11, "createdAt": 0}"#.utf8)
        let migrated = try BackupCodec.decode(old)
        #expect(migrated.cycleLogs == nil)
        #expect(migrated.formatVersion == BackupDocument.currentFormatVersion)
    }

    @Test(arguments: [CycleTrackingMode.pregnancy, .postpartum, .menopause])
    func pausedModesRoundTripAndOlderProfilesDecodeUnchanged(mode: CycleTrackingMode) throws {
        var document = sampleDocument()
        document.profile.cycleTracking = mode
        document.profile.noPeriodForAYear = true
        #expect(try BackupCodec.decode(BackupCodec.encode(document)) == document)
        let old = Data(#"{"formatVersion": 12, "createdAt": 0, "profile": {"cycleTracking": "menopause"}}"#.utf8)
        let migrated = try BackupCodec.decode(old)
        #expect(migrated.profile == AthleteProfile(cycleTracking: .menopause))
        #expect(migrated.formatVersion == BackupDocument.currentFormatVersion)
    }

    @Test func aVersion13BackupHasNoCyclePauseAndTheCurrentOneKeepsIt() throws {
        let old = Data(#"{"formatVersion": 13, "createdAt": 0, "profile": {"cycleTracking": "pregnancy"}}"#.utf8)
        let migrated = try BackupCodec.decode(old)
        #expect(migrated.formatVersion == BackupDocument.currentFormatVersion)
        #expect(!migrated.profile.cyclePausePending && migrated.profile.cyclePausedUntil == nil)
        var document = migrated
        document.profile.cyclePausePending = true
        document.profile.cyclePausedUntil = CalendarDay(year: 2026, month: 12, day: 1)
        #expect(try BackupCodec.decode(BackupCodec.encode(document)).profile == document.profile)
    }

    @Test func rejectsNewerFormatsAndOtherFiles() {
        #expect(throws: BackupError.newerFormat(99)) {
            try BackupCodec.decode(Data(#"{"formatVersion": 99, "createdAt": 0}"#.utf8))
        }
        #expect(throws: BackupError.notABackup) {
            try BackupCodec.decode(Data("Date,Exercise Name\n".utf8))
        }
    }

    @Test func exportsOnlyCustomOrChangedExercises() {
        var changed = ExerciseCatalog.builtIn[0]
        changed.secondaryMuscles.insert(.core)
        let custom = Exercise(name: "Mine", primaryMuscles: [.chest], isCustom: true)
        let all = [changed, custom] + ExerciseCatalog.builtIn.dropFirst()
        let exported = BackupCodec.exportableExercises(all: all)
        #expect(Set(exported.map(\.id)) == [changed.id, custom.id])
    }

    @Test func datedFileNameUsesTheDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let name = BackupCodec.datedFileName(for: Date(timeIntervalSince1970: 1_790_000_000), calendar: calendar)
        #expect(name.hasPrefix("Overreach-backup-2026-"))
        #expect(name.hasSuffix(".json"))
    }

    @Test func rotationAdjustmentsRoundTripAndOldProfilesHaveNone() throws {
        var document = sampleDocument()
        #expect(document.profile.rotationAdjustments.isEmpty)
        document.profile.record(RotationAdjustment(
            day: CalendarDay(year: 2026, month: 11, day: 18), kind: .swap(from: "b", to: "c"), reason: .runCarryover
        ))
        document.profile.record(RotationAdjustment(
            day: CalendarDay(year: 2026, month: 11, day: 20), kind: .postpone(days: 1)
        ))
        let decoded = try BackupCodec.decode(BackupCodec.encode(document))
        #expect(decoded == document)
        #expect(decoded.profile.rotationAdjustments.count == 2)

        let withoutField = Data(#"{"formatVersion": 1, "createdAt": 0, "profile": {"cycleTracking": "off"}}"#.utf8)
        #expect(try BackupCodec.decode(withoutField).profile.rotationAdjustments.isEmpty)
    }

    @Test func recordingTheSameAdjustmentTwiceKeepsOne() {
        var profile = AthleteProfile()
        let adjustment = RotationAdjustment(day: CalendarDay(year: 2026, month: 11, day: 18), kind: .postpone(days: 1))
        profile.record(adjustment)
        profile.record(adjustment)
        #expect(profile.rotationAdjustments == [adjustment])
    }
}
