import Domain
import Foundation

extension PlanImporter {
    static let strengthWindowDays = 0...6
    static let strengthWindowOccurrences = 1...14

    private struct StrengthWindowKey: Hashable {
        let routineID: UUID
        let occurrence: Int
        let week: Int?
    }

    static func strengthWindows(
        _ proposals: [PlanMessage.StrengthWindow], block: TrainingBlock, routines: RoutineIndex,
        field: String, issues: inout [PlanIssue]
    ) -> [TrainingBlock.StrengthWindow]? {
        var seen = Set<StrengthWindowKey>()
        let windows = proposals.enumerated().compactMap { index, window -> TrainingBlock.StrengthWindow? in
            let path = "\(field).strengthWindows[\(index)]"
            let before = issues.count
            check(window.startDay, strengthWindowDays, "\(path).startDay", &issues)
            check(window.endDay, strengthWindowDays, "\(path).endDay", &issues)
            if window.startDay > window.endDay {
                issues.append(.invalidValue(field: "\(path).endDay", value: "\(window.endDay)",
                                            expected: "at least startDay"))
            }
            check(window.week, 1...max(1, block.plannedWeeks ?? 0), "\(path).week", &issues)
            guard let id = routines.id(for: window.routine), block.routineIDs.contains(id) else {
                issues.append(.invalidValue(field: "\(path).routine", value: window.routine,
                                            expected: "a routine in this block's rotation"))
                return nil
            }
            guard strengthWindowOccurrences.contains(window.occurrence),
                  window.occurrence <= block.plannedSessionsPerWeek else {
                issues.append(.invalidValue(field: "\(path).occurrence", value: "\(window.occurrence)",
                                            expected: "a positive occurrence within the weekly strength target"))
                return nil
            }
            let key = StrengthWindowKey(routineID: id, occurrence: window.occurrence, week: window.week)
            if !seen.insert(key).inserted {
                issues.append(.invalidValue(field: path, value: window.routine,
                                            expected: "one window per routine occurrence and week"))
            }
            guard issues.count == before else { return nil }
            return .init(routineID: id, occurrence: window.occurrence, week: window.week,
                         startDay: window.startDay, endDay: window.endDay)
        }
        return windows.isEmpty ? nil : windows
    }
}
