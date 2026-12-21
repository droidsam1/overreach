import Domain
import Fixtures
import Foundation
import Testing

@Suite("Backup format 1 stays readable")
struct BackupFormatV1Tests {
    static let fixture = FrozenBackupV1.fixture

    private func id(_ number: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", number))!  // swiftlint:disable:this force_unwrapping
    }

    private func decoded() throws -> BackupDocument {
        try BackupCodec.decode(Data(Self.fixture.utf8))
    }

    @Test func everySectionLoads() throws {
        let document = try decoded()
        #expect(document.formatVersion == BackupDocument.currentFormatVersion)
        #expect(document.appVersion == "0.1.0")
        #expect(document.sessions.count == 2)
        #expect(document.exercises.count == 1)
        #expect(document.checkIns.count == 1)
        #expect(document.progressionSettings.count == 4)
        #expect(document.routines.count == 1)
    }

    @Test func sessionsKeepEveryDetail() throws {
        let session = try #require(try decoded().sessions.first { $0.id == id(10) })
        #expect(session.name == "Push A")
        #expect(session.notes == "Slept badly")
        #expect(session.sessionRPE == 8)
        #expect(session.focus == .strength)
        #expect(session.source == .app)
        #expect(session.durationSeconds == 3_600)
        #expect(session.entries.map(\.countsForProgression) == [true, false])
        #expect(session.entries[0].notes == "Felt strong")
        #expect(session.entries[0].sets.map(\.kind) == [.warmup, .working])
        #expect(session.entries[0].sets[1].rpe == 8.5)
        #expect(session.entries[1].sets.first?.kind == .dropSet)

        let imported = try #require(try decoded().sessions.first { $0.id == id(20) })
        #expect(imported.source == .strongImport)
        #expect(imported.entries.first?.sets.first?.durationSeconds == 30)
    }

    @Test func exercisesProfileAndSettingsKeepEveryDetail() throws {
        let document = try decoded()
        let exercise = try #require(document.exercises.first)
        #expect(exercise.isCustom)
        #expect(exercise.aliases == ["Hip thrust"])
        #expect(exercise.secondaryMuscles == [.hamstrings])
        #expect(exercise.equipment == .machine)

        let profile = document.profile
        #expect(profile.effortScale == .repsInReserve)
        #expect(profile.goal?.priorityLifts == [id(1)])
        #expect(profile.goal?.targetDate == CalendarDay(year: 2027, month: 3, day: 1))
        #expect(profile.declaredBlocks.first?.plannedWeeks == 6)
        #expect(profile.walkingRoutine.hasDog)
        #expect(profile.bodyMassKg == 80.5)

        let schemes = document.progressionSettings.map(\.settings.scheme)
        #expect(schemes == [
            .doubleProgression(sets: 3, minReps: 8, maxReps: 12, targetRPE: 8.5),
            .repCycle(sets: 4, repBlocks: [12, 8, 5], targetRPE: 8),
            .linearLoad(sets: 5, reps: 5, targetRPE: 8),
            .rpeBased(sets: 4, reps: 4, targetRPE: 8),
        ])
        #expect(document.progressionSettings.first?.settings.focus == .hypertrophy)
        #expect(document.progressionSettings.first?.settings.isMainLift == true)
        #expect(document.routines.first?.exerciseIDs == [id(1)])
        #expect(document.checkIns.first?.note == "Tired")
    }

    @Test func itRoundTripsWithTheCurrentEncoder() throws {
        let document = try decoded()
        #expect(try BackupCodec.decode(try BackupCodec.encode(document)) == document)
    }

    @Test func newerFormatsAreRefusedAndOlderOnesNeedAStep() throws {
        let newer = Self.fixture.replacingOccurrences(of: "\"formatVersion\" : 1", with: "\"formatVersion\" : 99")
        #expect(throws: BackupError.newerFormat(99)) { try BackupCodec.decode(Data(newer.utf8)) }
        let older = Self.fixture.replacingOccurrences(of: "\"formatVersion\" : 1", with: "\"formatVersion\" : 0")
        #expect(throws: BackupError.notABackup) { try BackupCodec.decode(Data(older.utf8)) }
    }

    @Test func sectionsAddedLaterAreOptional() throws {
        let minimal = #"{"formatVersion": 1, "createdAt": 0}"#
        let document = try BackupCodec.decode(Data(minimal.utf8))
        #expect(document.sessions.isEmpty)
        #expect(document.routines.isEmpty)
        #expect(document.profile == AthleteProfile())
    }
}
