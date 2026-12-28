import DiagnosticsStore
import Domain
import Foundation
import Testing

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func event(ago: TimeInterval = 0) -> DiagnosticEvent {
    DiagnosticEvent(attemptID: UUID(), operation: .healthRead, outcome: .succeeded, date: now - ago)
}

private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
}

private func journal(_ directory: URL, at date: Date = now) -> FileDiagnosticJournal {
    FileDiagnosticJournal(directory: directory, now: { date })
}

@Test func journalSurvivesRestartAndStaysOutOfBackups() async throws {
    let directory = temporaryDirectory()
    let recorded = event()
    await journal(directory).record(recorded)
    #expect(await journal(directory).events() == [recorded])
    let fresh = URL(filePath: directory.path, directoryHint: .isDirectory)
    #expect(try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
}

@Test func journalKeepsEveryConcurrentWrite() async {
    let directory = temporaryDirectory()
    let sut = journal(directory)
    let events = (0..<100).map { _ in event() }
    await withTaskGroup(of: Void.self) { group in
        for item in events { group.addTask { await sut.record(item) } }
    }
    #expect(Set(await journal(directory).events()) == Set(events))
}

@Test func journalPrunesTheFileAfterSevenDays() async {
    let directory = temporaryDirectory()
    await journal(directory).record(event())
    #expect(await journal(directory, at: now + 8 * 86_400).events().isEmpty)
    #expect(await journal(directory).events().isEmpty)
}

@Test func journalReplacesACorruptFile() async throws {
    let directory = temporaryDirectory()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Data("{broken".utf8).write(to: directory.appending(path: "journal.json"))
    let recorded = event()
    await journal(directory).record(recorded)
    #expect(await journal(directory).events() == [recorded])
}

private func setPermissions(_ permissions: Int, of url: URL) throws {
    try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
}

@Test func journalRewritesAFileItCannotUse() async throws {
    let directory = temporaryDirectory()
    let file = directory.appending(path: "journal.json")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Data(repeating: 0x20, count: 300 * 1024).write(to: file)
    #expect(await journal(directory).events().isEmpty)
    #expect(try Data(contentsOf: file) == Data("[]".utf8))
}

@Test func journalKeepsEventsWhenWritingFails() async throws {
    // A read-only directory: the file is reported missing and cannot be created.
    let directory = temporaryDirectory()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try setPermissions(0o500, of: directory)
    let sut = journal(directory)
    let first = event(ago: 1), second = event()
    await sut.record(first)
    await sut.record(second)
    #expect(await sut.events() == [first, second])
    #expect(!FileManager.default.fileExists(atPath: directory.appending(path: "journal.json").path))
    try setPermissions(0o700, of: directory)
    let third = event()
    await sut.record(third)
    #expect(await journal(directory).events() == [first, second, third])
}

@Test func journalDoesNotOverwriteAFileItCannotRead() async throws {
    let directory = temporaryDirectory()
    let file = directory.appending(path: "journal.json")
    let first = event(ago: 1), second = event()
    await journal(directory).record(first)
    try setPermissions(0o000, of: file)
    let sut = journal(directory)
    await sut.record(second)
    #expect(await sut.events() == [second])
    try setPermissions(0o600, of: file)
    #expect(await sut.events() == [first, second])
    #expect(await journal(directory).events() == [first, second])
}

@Test func journalClears() async throws {
    let directory = temporaryDirectory()
    let sut = journal(directory)
    await sut.record(event())
    try await sut.clear()
    #expect(await sut.events().isEmpty)
    #expect(await journal(directory).events().isEmpty)
}
