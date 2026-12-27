import Domain
import Foundation

/// Allows exporting the current in-memory state when persistent storage failed to open.
/// Operations that imply durable storage fail closed so imports cannot be reported as restored.
public struct UnavailableStorageBackupService: BackupService {
    public let isExportOnly = true
    private let exportService: any BackupService

    public init(exportService: any BackupService) {
        self.exportService = exportService
    }

    public func isConfigured() async -> Bool { false }
    public func folderName() async -> String? { nil }

    public func configure(folder: URL) async throws {
        throw BackupError.folderUnavailable
    }

    public func backUp(now: Date) async throws -> BackupSummary {
        throw BackupError.folderUnavailable
    }

    public func backUpIfConfigured(now: Date) async -> Bool { false }
    public func exportData(now: Date) async throws -> Data { try await exportService.exportData(now: now) }
    public func latestBackup() async throws -> BackupDocument? { nil }

    public func restore(from data: Data) async throws -> BackupSummary {
        throw BackupError.folderUnavailable
    }

    public func hasUserData() async throws -> Bool { try await exportService.hasUserData() }
}
