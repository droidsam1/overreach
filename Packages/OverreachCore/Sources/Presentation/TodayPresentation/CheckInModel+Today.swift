import Domain
import Foundation
import PresentationKit

extension CheckInModel {
    /// Today's check-in for a screen other than Today. It starts from the stored answers, and throws when they cannot
    /// be read, so saving never replaces them unseen.
    public static func today(
        checkIns: any CheckInRepository, backup: (any BackupService)? = nil, now: Date = .now,
        calendar: Calendar = .current
    ) async throws -> CheckInModel {
        let day = CalendarDay(now, calendar: calendar)
        let existing = try await checkIns.checkIn(for: day)
        return CheckInModel(day: day, existing: existing, checkIns: checkIns, backup: backup)
    }

    public static var unavailableMessage: String { L10n.text("Could not read today's check-in. Try again.") }
}
