import Domain
import Foundation

extension HistoryModel {
    func loadWalks(from start: Date, to now: Date) async -> (walks: [WalkBout], failed: Bool) {
        let calendar = calendar.calendar
        let range = CalendarDay(start, calendar: calendar)...CalendarDay(now, calendar: calendar)
        var walks: [WalkKey: WalkBout] = [:]
        var failed = false
        for source in activitySources {
            let days: [DailyActivity]
            do {
                days = try await source.dailyActivity(in: range)
            } catch {
                failed = true
                continue
            }
            for walk in days.flatMap(\.walks) where walk.start >= start && walk.start <= now {
                guard walk.durationSeconds.isFinite, walk.durationSeconds > 0 else { continue }
                walks[WalkKey(walk)] = walk
            }
        }
        return (walks.values.sorted { ($0.start, $0.source.rawValue) < ($1.start, $1.source.rawValue) }, failed)
    }
}
