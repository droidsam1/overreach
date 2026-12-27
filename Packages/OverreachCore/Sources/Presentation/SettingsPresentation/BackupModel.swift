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
    public private(set) var message: String?
    public private(set) var isWorking = false
    /// A backup found at launch while the store is empty. The app offers to restore it.
    public private(set) var restoreOffer: BackupSummary?
    /// Data waiting for the user to confirm a restore.
    public private(set) var pendingRestore: BackupSummary?
    /// The device has sessions or other user data.
    public private(set) var hasUserData = false
    /// Another screen (the first-run setup) asked Settings to open the folder picker.
    public var isRequestingFolderChoice = false

    private var pendingData: Data?
    private var offeredDocument: BackupDocument?
    private var candidateFolder: URL?
    private let service: any BackupService
    private let clock: @Sendable () -> Date

    /// Age at which the latest backup counts as missing.
    static let staleAfter: TimeInterval = 7 * 86_400

    public init(service: any BackupService, clock: @escaping @Sendable () -> Date = { Date() }) {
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
            if $0.sessions == 0 && !$0.hasGarminData {
                return L10n.format("A backup from {1} was found in your backup folder.", Self.dateText($0.createdAt))
            }
            return L10n.format(
                "A backup with {1} sessions from {2} was found in your backup folder.",
                $0.sessions, Self.dateText($0.createdAt)
            ) + Self.garminDetails($0)
        }
    }

    public var lastBackupText: String? { lastBackup.map { Self.dateText($0.createdAt) } }
    public var isExportOnly: Bool { service.isExportOnly }

    /// Automatic backups fail silently, so a missing folder or a folder without a recent copy is pointed out here.
    public var backupWarning: String? {
        if isExportOnly {
            return L10n.text(
                "Local storage could not open. Changes are temporary. Export them before closing the app."
            )
        }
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
        guard !isExportOnly else { return }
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

    /// SwiftUI dismisses the dialog before the button's task runs. Only Cancel discards the bytes.
    public var isConfirmingRestore: Bool {
        get { pendingRestore != nil }
        set { if !newValue { pendingRestore = nil } }
    }

    /// Both buttons dismiss the alert before the Restore task can run. Only "Not now" discards the folder.
    public var isOfferingRestore: Bool {
        get { restoreOffer != nil }
        set { if !newValue { restoreOffer = nil } }
    }

    public func load() async {
        hasUserData = (try? await service.hasUserData()) ?? false
        isConfigured = await service.isConfigured()
        folderName = await service.folderName()
        lastBackup = try? await service.latestBackup()?.summary
    }

    public func chooseFolder(_ url: URL, forRestore: Bool = false) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        message = nil
        declineRestoreOffer()
        do {
            // A setup profile must not authorize writes to a folder we have not restored yet.
            if let existing = try await service.previewBackup(in: url), existing.hasUserData {
                candidateFolder = url
                offer(existing)
            } else if forRestore {
                message = L10n.text("No backup found. Choose the folder containing your backup.")
            } else {
                try await service.configure(folder: url)
                await load()
                await writeBackup()
            }
        } catch BackupError.newerFormat {
            message = L10n.text("This backup was made by a newer version of Overreach. Update the app first.")
        } catch BackupError.notABackup {
            message = L10n.text("That file is not an Overreach backup.")
        } catch {
            message = L10n.text("Could not use that folder.")
        }
    }

    private var canWriteBackup: Bool {
        !isWorking && offeredDocument == nil && candidateFolder == nil && pendingRestore == nil
    }

    public func backUpNow() async {
        guard canWriteBackup else { return }
        isWorking = true
        defer { isWorking = false }
        await writeBackup()
    }

    private func writeBackup() async {
        do {
            lastBackup = try await service.backUp(now: clock())
            message = nil
        } catch BackupError.notConfigured {
            message = L10n.text("Choose a backup folder first.")
        } catch BackupError.newerFormat {
            message = L10n.text("This backup was made by a newer version of Overreach. Update the app first.")
        } catch BackupError.notABackup {
            message = L10n.text("That file is not an Overreach backup.")
        } catch BackupError.wouldOverwriteWithEmpty {
            message = L10n.text("The backup contains data this device is missing. Restore it before backing up.")
        } catch {
            message = L10n.text("Backup failed. Check that the folder is still available.")
        }
    }

    /// Writes the export to a temporary file for the share sheet.
    public func exportFile() async -> URL? {
        do {
            let data = try await service.exportData(now: clock())
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(BackupCodec.fileName)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            message = L10n.text("Could not export your data.")
            return nil
        }
    }

    public func fileCouldNotBeOpened() {
        message = L10n.text("Could not open that file. Try choosing it again.")
    }

    public func folderCouldNotBeOpened() {
        message = L10n.text("Could not open that folder. Try choosing it again.")
    }

    /// Reads a backup file and asks for confirmation before restoring.
    public func prepareRestore(fileData: Data) {
        cancelRestore()
        do {
            pendingRestore = try BackupCodec.decode(fileData).summary
            pendingData = fileData
            message = nil
        } catch BackupError.newerFormat {
            message = L10n.text("This backup was made by a newer version of Overreach. Update the app first.")
        } catch {
            message = L10n.text("That file is not an Overreach backup.")
        }
    }

    public func confirmRestore() async {
        guard !isWorking, let data = pendingData else { return }
        cancelRestore()
        isWorking = true
        defer { isWorking = false }
        await restore(data)
    }

    public func cancelRestore() {
        pendingData = nil
        pendingRestore = nil
    }

    // MARK: Fresh install

    /// On launch: if the store is empty and the backup folder has a backup, offer to restore it.
    public func checkRestoreOffer() async {
        guard !isWorking, offeredDocument == nil, candidateFolder == nil,
              (try? await service.hasUserData()) == false,
              let backup = try? await service.latestBackup(), backup.hasUserData else { return }
        guard !isWorking, offeredDocument == nil, candidateFolder == nil else { return }
        offer(backup)
    }

    private func offer(_ backup: BackupDocument) {
        offeredDocument = backup
        restoreOffer = backup.summary
    }

    public func acceptRestoreOffer() async {
        guard !isWorking, let confirmed = offeredDocument else { return }
        isWorking = true
        defer { isWorking = false }
        restoreOffer = nil
        offeredDocument = nil
        do {
            let folder = candidateFolder
            let backup: BackupDocument?
            if let folder {
                backup = try await service.previewBackup(in: folder)
            } else {
                backup = try await service.latestBackup()
            }
            guard let backup, backup.hasUserData else { throw BackupError.notABackup }
            guard backup == confirmed else {
                offer(backup)
                return
            }
            // The service protects the source across retries, including a retry through the file picker.
            candidateFolder = nil
            await restore(try BackupCodec.encode(backup), thenConfigure: folder)
        } catch {
            candidateFolder = nil
            message = L10n.text("Restore failed.")
        }
    }

    public func declineRestoreOffer() {
        restoreOffer = nil
        offeredDocument = nil
        candidateFolder = nil
    }

    /// Automatic backup (after a session, when the app goes to the background). Silent when not configured.
    public func backUpIfConfigured() async {
        guard canWriteBackup else { return }
        isWorking = true
        defer { isWorking = false }
        if await service.backUpIfConfigured(now: clock()) {
            lastBackup = try? await service.latestBackup()?.summary
        }
        hasUserData = (try? await service.hasUserData()) ?? hasUserData
    }

    private func restore(_ data: Data, thenConfigure folder: URL? = nil) async {
        do {
            let summary = try await service.restore(from: data)
            if let folder {
                do {
                    try await service.configure(folder: folder)
                    await load()
                } catch {
                    message = L10n.text("Backup restored. Choose a folder to enable automatic backups.")
                    return
                }
            }
            if summary.sessions == 0 && !summary.hasGarminData {
                message = L10n.text("Backup restored.")
            } else {
                message = L10n.format("Restored {1} sessions.", summary.sessions) + Self.garminDetails(summary)
            }
        } catch BackupError.profileConflict {
            message = L10n.text(
                "This backup contains only a different profile. Your profile and the backup are unchanged."
            )
        } catch {
            message = L10n.text("Restore failed. Nothing already on this device was removed.")
        }
    }
}
