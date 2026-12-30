import Domain
import Foundation
import SwiftData

@Model
final class CycleLogRecord {
    /// `CalendarDay.description`, e.g. `2026-11-16`.
    var dayKey = ""
    var payload = Data()

    init(dayKey: String, payload: Data) {
        self.dayKey = dayKey
        self.payload = payload
    }
}

extension SwiftDataStore: CycleLogRepository {
    public func cycleLogs(in range: ClosedRange<CalendarDay>) throws -> [CycleDayLog] {
        let lower = range.lowerBound.description
        let upper = range.upperBound.description
        let descriptor = FetchDescriptor<CycleLogRecord>(
            predicate: #Predicate { $0.dayKey >= lower && $0.dayKey <= upper },
            sortBy: [SortDescriptor(\.dayKey)]
        )
        let decoder = JSONDecoder()
        return try modelContext.fetch(descriptor).map { try decoder.decode(CycleDayLog.self, from: $0.payload) }
    }

    public func save(_ log: CycleDayLog) throws {
        let key = log.day.description
        let payload = try JSONEncoder().encode(log)
        let descriptor = FetchDescriptor<CycleLogRecord>(predicate: #Predicate { $0.dayKey == key })
        let existing = try modelContext.fetch(descriptor)
        if let record = existing.first {
            record.payload = payload
        } else {
            modelContext.insert(CycleLogRecord(dayKey: key, payload: payload))
        }
        try modelContext.save()
    }

    public func deleteCycleLog(on day: CalendarDay) throws {
        let key = day.description
        try modelContext.delete(model: CycleLogRecord.self, where: #Predicate { $0.dayKey == key })
        try modelContext.save()
    }

    public func deleteAllCycleLogs() throws {
        try modelContext.delete(model: CycleLogRecord.self)
        try modelContext.save()
    }
}
