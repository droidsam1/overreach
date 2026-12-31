import Domain
import Foundation
import Testing

@testable import Persistence

private actor RestoreJournal: DiagnosticSink {
    var events: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { events.append(event) }
}

private actor FailingWorkouts: WorkoutRepository {
    private var saved: [StrengthSession] = []
    func sessions(from start: Date, to end: Date) -> [StrengthSession] { saved }
    func save(_ session: StrengthSession) throws {
        guard saved.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        saved.append(session)
    }
    func deleteSession(id: UUID) throws {}
}

private struct FailingCheckIns: CheckInRepository {
    func checkIn(for day: CalendarDay) -> CheckIn? { nil }
    func checkIns(in range: ClosedRange<CalendarDay>) -> [CheckIn] { [] }
    func save(_ checkIn: CheckIn) throws { throw CocoaError(.fileWriteUnknown) }
}

private actor UnconfiguredDestination: BackupDestination {
    func isConfigured() -> Bool { false }
    func folderName() -> String? { nil }
    func configure(folder: URL) throws {}
    func write(_ data: Data, at date: Date) throws {}
    func latest() -> Data? { nil }
}

struct RestoreDiagnosticTests {
    @Test func failedRestoreReportsEarlierWritesWithoutRollingThemBack() async throws {
        let store = InMemoryStore(exercises: [])
        let journal = RestoreJournal()
        let service = RepositoryBackupService(
            workouts: store, exercises: store, checkIns: FailingCheckIns(), profiles: store,
            progression: store, routines: store, cycleLogs: store, destination: UnconfiguredDestination(),
            diagnostics: journal
        )
        let exercise = Exercise(name: "Private exercise", primaryMuscles: [.quadriceps], isCustom: true)
        let day = CalendarDay(year: 2026, month: 12, day: 30)
        let data = try BackupCodec.encode(BackupDocument(createdAt: .now, exercises: [exercise],
                                                          checkIns: [CheckIn(day: day, energy: 4)]))
        let id = UUID()
        do {
            _ = try await service.restore(from: data, attemptID: id)
            Issue.record("Expected restore to fail")
        } catch BackupRestoreFailure.partial {
        } catch {
            Issue.record("Expected a partial restore failure")
        }
        let events = await journal.events
        #expect(events.count == 1)
        #expect(events.first?.operation == .backupRestoreWrite)
        #expect(events.first?.attemptID == id)
        #expect(events.first?.outcome == .partial)
        #expect(try await store.allExercises().contains(exercise))
    }

    @Test func failedSessionSaveReportsPartialRestore() async throws {
        let store = InMemoryStore(exercises: [])
        let workouts = FailingWorkouts()
        let journal = RestoreJournal()
        let service = RepositoryBackupService(
            workouts: workouts, exercises: store, checkIns: store, profiles: store,
            progression: store, routines: store, cycleLogs: store, destination: UnconfiguredDestination(),
            diagnostics: journal
        )
        let sessions = [
            StrengthSession(name: "First", startedAt: .now),
            StrengthSession(name: "Second", startedAt: .now)
        ]
        let data = try BackupCodec.encode(BackupDocument(createdAt: .now, sessions: sessions))
        do {
            _ = try await service.restore(from: data)
            Issue.record("Expected a partial restore failure")
        } catch BackupRestoreFailure.partial {
        } catch {
            Issue.record("Expected a partial restore failure")
        }
        #expect(await journal.events.first?.outcome == .partial)
        #expect(await workouts.sessions(from: .distantPast, to: .distantFuture).count == 1)
    }

    @Test func malformedBackupFailsBeforeWriting() async throws {
        let store = InMemoryStore(exercises: [])
        let journal = RestoreJournal()
        let service = RepositoryBackupService(
            workouts: store, exercises: store, checkIns: store, profiles: store,
            progression: store, routines: store, cycleLogs: store, destination: UnconfiguredDestination(),
            diagnostics: journal
        )
        do {
            _ = try await service.restore(from: Data("private input".utf8))
            Issue.record("Expected restore to fail")
        } catch {}
        #expect(await journal.events.first?.outcome == .failed(reason: .decoding))
        #expect(try await store.allExercises().isEmpty)
    }
}
