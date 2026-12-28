import Foundation

/// Accumulates decoded responses for one sync, including overlapping activity pages.
struct GarminSyncRecords {
    var hrv: [GarminHRVNight] = []
    var sleep: [GarminSleep] = []
    var summaries: [GarminDailySummary] = []
    var vo2Max: [GarminVO2Max] = []
    var activitiesByID: [String: GarminActivity] = [:]
    var skipped = 0

    mutating func decode(_ data: Data, endpoint: GarminEndpoint) throws -> GarminEndpoint? {
        switch endpoint {
        case .hrv:
            let decoded = try GarminDecoding.hrvNights(from: data)
            hrv += decoded.records
            skipped += decoded.skipped
        case .sleep:
            let decoded = try GarminDecoding.sleeps(from: data)
            sleep += decoded.records
            skipped += decoded.skipped
        case .dailySummaries:
            let decoded = try GarminDecoding.dailySummaries(from: data)
            summaries += decoded.records
            skipped += decoded.skipped
        case .vo2Max:
            let decoded = try GarminDecoding.vo2Max(from: data)
            vo2Max += decoded.records
            skipped += decoded.skipped
        case .activitySplits, .activityFIT:
            break  // optional enrichment after the activity list
        case let .activities(window, start, limit):
            let decoded = try GarminDecoding.activities(from: data)
            // Offset pages can overlap when new activities arrive during a sync.
            decoded.records.forEach { activity in
                activitiesByID[activity.id] = activity
            }
            skipped += decoded.skipped
            let page = start / max(1, limit) + 1
            if decoded.records.count + decoded.skipped >= limit, page < GarminService.maximumActivityPages {
                return .activities(window, start: start + limit, limit: limit)
            }
        }
        return nil
    }
}
