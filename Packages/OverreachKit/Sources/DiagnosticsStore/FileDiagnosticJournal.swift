import Domain
import Foundation

/// The diagnostic journal as one local file, excluded from device backups and from Overreach's own (ADR-0075).
/// The actor keeps file work off the UI and serializes concurrent writers. Use one instance per file.
public actor FileDiagnosticJournal: DiagnosticJournal {
    private let directory: URL
    private let file: URL
    private let now: @Sendable () -> Date
    /// Events read from disk; `nil` until the file could be read.
    private var stored: [DiagnosticEvent]?
    /// Recorded while the file could not be read, so that it is not overwritten.
    private var pending: [DiagnosticEvent] = []
    /// A file read from disk is rewritten once, so that junk or entries this build skips do not outlive the bounds.
    private var rewritesFile = false

    public init(directory: URL? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        let support = URL.applicationSupportDirectory
        let root = directory ?? support.appending(path: "Diagnostics", directoryHint: .isDirectory)
        self.directory = root
        self.file = root.appending(path: "journal.json")
        self.now = now
    }

    public func record(_ event: DiagnosticEvent) async {
        pending.append(event)
        update()
    }

    public func events() async -> [DiagnosticEvent] {
        update()
    }

    public func clear() async throws {
        if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
        stored = []
        pending = []
    }

    /// Loads, applies the bounds and writes what changed. A failed write keeps the events in memory for the next one.
    @discardableResult
    private func update() -> [DiagnosticEvent] {
        if stored == nil { stored = read() }
        guard let current = stored else {
            pending = DiagnosticRetention.bounded(pending, now: now()).events
            return pending
        }
        let all = current + pending
        let bounded = DiagnosticRetention.bounded(all, now: now())
        stored = bounded.events
        if rewritesFile || !pending.isEmpty || bounded.events.count != all.count {
            rewritesFile = false
            pending = []
            write(bounded.data)
        }
        return bounded.events
    }

    /// `nil` when an existing file cannot be read now. A missing or corrupt file is an empty journal.
    private func read() -> [DiagnosticEvent]? {
        do {
            let data = try Data(contentsOf: file)
            rewritesFile = true
            return DiagnosticRetention.decode(data) ?? []
        } catch CocoaError.fileReadNoSuchFile {
            return []
        } catch {
            return nil
        }
    }

    private func write(_ data: Data) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var excluded = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try excluded.setResourceValues(values)
            try data.write(to: file, options: .atomic)
        } catch {
            // Nothing to report to: this is the report. The next event writes the whole journal again.
        }
    }
}
