import Domain
import Foundation
import Observation
import PresentationKit

/// Backup folder, manual backup/export, restore, and the "restore your data?" offer on a fresh install.
@MainActor
@Observable
public final class BackupModel {
    public private(set) var isConfigured = false
    public private(set) var folderName: String?
    public private(set) var lastBackup: BackupSummary?
    public private(set) var diagnosticAttemptID: UUID?
    public private(set) var message: String?
    public private(set) var isWorking = false
    public private(set) var storageWarning: String?
    /// A backup found at launch while the store is empty. The app offers to restore it.
    public private(set) var restoreOffer: BackupSummary?
    /// Data waiting for the user to confirm a restore.
    public private(set) var pendingRestore: BackupSummary?
    /// The device has sessions or other user data.
    public private(set) var hasUserData = false
    /// Another screen (the first-run setup) asked Settings to open the folder picker.
    public var isRequestingFolderChoice = false

    private var pendingData: Data?
    private let diagnostics: any DiagnosticSink
    private var restoreAttemptID = UUID()
    private let service: any BackupService
    private let clock: @Sendable () -> Date

    /// Age at which the latest backup counts as missing.
    static let staleAfter: TimeInterval = 7 * 86_400

    public init(
        service: any BackupService, diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal(),
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.diagnostics = diagnostics
        self.service = service
        self.clock = clock
    }

    // MARK: Screen state

    /// "120 sessions from 17 Nov 2026 at 10:30. Items are merged by id: nothing is duplicated."
    public var pendingRestoreMessage: String? {
        pendingRestore.map {
            Self.describe($0) + " " + L10n.text("Items are merged by id: nothing is duplicated.")
        }
    }

    /// "A backup with 120 sessions from … was found in your backup folder."
    public var restoreOfferMessage: String? {
        restoreOffer.map {
            L10n.format(
                "A backup with {1} sessions from {2} was found in your backup folder.",
                $0.sessions, Self.dateText($0.createdAt)
            ) + Self.garminDetails($0)
        }
    }

    public var lastBackupText: String? { lastBackup.map { Self.dateText($0.createdAt) } }

    /// Automatic backups fail silently, so a missing folder or a folder without a recent copy is pointed out here.
    public var backupWarning: String? {
        guard isConfigured else {
            guard hasUserData else { return nil }
            return L10n.text(
                "Your data is only on this iPhone. Choose an iCloud Drive folder: the app then backs up on its own, "
                    + "and you can restore it if you delete the app."
            )
        }
        if let lastBackup, clock().timeIntervalSince(lastBackup.createdAt) < Self.staleAfter { return nil }
        return L10n.text("No recent backup found in this folder. Check that it is still available, then back up now.")
    }

    /// 1 when the backup needs attention, for the Settings tab badge.
    public var badgeCount: Int { backupWarning == nil ? 0 : 1 }

    /// Opens the folder picker in Settings (e.g. "Restore from a backup" in the first-run setup). After a
    /// reinstall, choosing the folder that holds the backup offers to restore it.
    public func requestFolderChoice() {
        isRequestingFolderChoice = true
    }

    static func describe(_ summary: BackupSummary) -> String {
        L10n.format("{1} sessions from {2}.", summary.sessions, dateText(summary.createdAt)) + garminDetails(summary)
    }

    private static func garminDetails(_ summary: BackupSummary) -> String {
        guard summary.hasGarminData else { return "" }
        return " " + L10n.format(
            "Garmin activities: {1}. Days with metrics: {2}.", summary.garminActivities, summary.garminMetricDays
        )
    }

    static func dateText(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    /// Drives the restore confirmation; setting it to `false` cancels.
    public var isConfirmingRestore: Bool {
        get { pendingRestore != nil }
        set { if !newValue { cancelRestore() } }
    }

    /// Drives the fresh-install restore offer; setting it to `false` declines.
    public var isOfferingRestore: Bool {
        get { restoreOffer != nil }
        set { if !newValue { declineRestoreOffer() } }
    }

    public func load() async {
        storageWarning = StoredRecordWarning.message(count: (try? await service.unreadableRecordCount()) ?? 0)
        hasUserData = (try? await service.hasUserData()) ?? false
        isConfigured = await service.isConfigured()
        folderName = await service.folderName()
        lastBackup = try? await service.latestBackup()?.summary
    }

    public func chooseFolder(_ url: URL) async {
        diagnosticAttemptID = nil
        let attempt = DiagnosticAttempt(.backupFolder, sink: diagnostics)
        do {
            try await service.configure(folder: url)
            await attempt.finish(.succeeded)
            await load()
            // A folder with an existing backup on a device without data (e.g. after a reinstall): offer to restore
            // instead of backing up an empty store over it.
            await checkRestoreOffer()
            if restoreOffer == nil { await backUpNow() }
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .unavailable))
            diagnosticAttemptID = attempt.id
            message = L10n.text("Could not use that folder.")
        }
    }

    public func backUpNow() async {
        let id = UUID()
        diagnosticAttemptID = id
        isWorking = true
        defer { isWorking = false }
        do {
            lastBackup = try await service.backUp(now: clock(), attemptID: id)
            diagnosticAttemptID = nil
            message = nil
        } catch let BackupError.unreadableRecords(count) {
            storageWarning = StoredRecordWarning.message(count: count)
            message = L10n.text("Backup was not replaced. Export a partial copy to recover readable records.")
        } catch BackupError.notConfigured {
            message = L10n.text("Choose a backup folder first.")
        } catch BackupError.wouldOverwriteWithEmpty {
            message = L10n.text("The backup contains data this device is missing. Restore it before backing up.")
        } catch {
            message = L10n.text("Backup failed. Check that the folder is still available.")
        }
    }

    /// Writes the export to a temporary file for the share sheet.
    public func exportFile() async -> URL? {
        diagnosticAttemptID = nil
        let attempt = DiagnosticAttempt(.backupExport, sink: diagnostics)
        do {
            let skipped = try await service.unreadableRecordCount()
            let data = try await service.exportData(now: clock())
            if skipped > 0 { diagnosticAttemptID = attempt.id }
            storageWarning = StoredRecordWarning.message(count: skipped)
            message = skipped > 0
                ? L10n.text("This export is partial. Unreadable records are still on this device.") : nil
            let name = skipped > 0 ? "Overreach-partial-export.json" : BackupCodec.fileName
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            await attempt.finish(
                skipped > 0 ? .partial : .succeeded, counts: DiagnosticCounts(decoded: 0, skipped: skipped)
            )
            return url
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            diagnosticAttemptID = attempt.id
            message = L10n.text("Could not export your data.")
            return nil
        }
    }

    public func fileCouldNotBeOpened() async {
        let attempt = DiagnosticAttempt(.backupFile, sink: diagnostics)
        await attempt.finish(.failed(reason: .unavailable))
        diagnosticAttemptID = attempt.id
        message = L10n.text("Could not open that file. Try choosing it again.")
    }

    public func folderCouldNotBeOpened() async {
        let attempt = DiagnosticAttempt(.backupFolder, sink: diagnostics)
        await attempt.finish(.failed(reason: .unavailable))
        diagnosticAttemptID = attempt.id
        message = L10n.text("Could not open that folder. Try choosing it again.")
    }

    /// Reads a backup file and asks for confirmation before restoring.
    public func prepareRestore(fileData: Data) async {
        diagnosticAttemptID = nil
        restoreAttemptID = UUID()
        let attempt = DiagnosticAttempt(.backupPreview, sink: diagnostics, id: restoreAttemptID)
        pendingRestore = nil
        pendingData = nil
        await DiagnosticAttempt(.backupFile, sink: diagnostics, id: restoreAttemptID).finish(.succeeded)
        do {
            pendingRestore = try BackupCodec.decode(fileData).summary
            pendingData = fileData
            message = nil
            await attempt.finish(.succeeded)
        } catch BackupError.newerFormat {
            await attempt.finish(.failed(reason: .decoding))
            diagnosticAttemptID = attempt.id
            message = L10n.text("This backup was made by a newer version of Overreach. Update the app first.")
        } catch {
            await attempt.finish(.failed(reason: .decoding))
            diagnosticAttemptID = attempt.id
            message = L10n.text("That file is not an Overreach backup.")
        }
    }

    public func confirmRestore() async {
        guard let data = pendingData else { return }
        await restore(data, id: restoreAttemptID)
        pendingData = nil
        pendingRestore = nil
    }

    public func pickerCancelled(_ folder: Bool) async {
        await DiagnosticAttempt(folder ? .backupFolder : .backupFile, sink: diagnostics).finish(.cancelled)
    }

    public func cancelRestore() {
        pendingData = nil
        pendingRestore = nil
    }

    // MARK: Fresh install

    /// On launch: if the store is empty and the backup folder has a backup, offer to restore it.
    public func checkRestoreOffer() async {
        guard (try? await service.hasUserData()) == false,
              let backup = try? await service.latestBackup(),
              backup.summary.sessions > 0 || backup.summary.hasGarminData else { return }
        restoreOffer = backup.summary
    }

    public func acceptRestoreOffer() async {
        restoreOffer = nil
        let attempt = DiagnosticAttempt(.backupRestore, sink: diagnostics)
        var failure: DiagnosticFailure = .unavailable
        do {
            guard let backup = try await service.latestBackup() else { throw BackupError.notConfigured }
            failure = .persistence
            let data = try BackupCodec.encode(backup)
            await restore(data, id: attempt.id)
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: failure))
            diagnosticAttemptID = attempt.id
            message = L10n.text("Restore failed.")
        }
    }

    public func declineRestoreOffer() {
        restoreOffer = nil
    }

    /// Automatic backup (after a session, when the app goes to the background). Silent when not configured.
    public func backUpIfConfigured() async {
        if await service.backUpIfConfigured(now: clock()) {
            lastBackup = try? await service.latestBackup()?.summary
        }
        hasUserData = (try? await service.hasUserData()) ?? hasUserData
    }

    private func restore(_ data: Data, id: UUID = UUID()) async {
        diagnosticAttemptID = nil
        let attempt = DiagnosticAttempt(.backupRestore, sink: diagnostics, id: id)
        isWorking = true
        defer { isWorking = false }
        do {
            let summary = try await service.restore(from: data, attemptID: id)
            await attempt.finish(.succeeded)
            message = L10n.format("Restored {1} sessions.", summary.sessions) + Self.garminDetails(summary)
        } catch BackupRestoreFailure.uncertain {
            await attempt.finish(.failed(reason: .unavailable))
            diagnosticAttemptID = id
            message = L10n.text("Restore failed. Nothing already on this device was removed.")
        } catch BackupRestoreFailure.partial {
            await attempt.finish(.partial)
            diagnosticAttemptID = id
            message = L10n.text("Restore stopped. Some data was already restored. You can safely restore again.")
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            diagnosticAttemptID = id
            message = L10n.text("Restore failed. Nothing already on this device was removed.")
        }
    }
}
