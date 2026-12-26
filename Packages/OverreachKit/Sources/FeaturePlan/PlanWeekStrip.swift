import DesignSystem
import Domain
import DomainDisplay
import PlanPresentation
import SwiftUI

struct PlanWeekStrip: View {
    let days: [PlanWeekDay]

    var body: some View {
        WeekStrip(days: days.map(Self.weekDay))
    }

    private static func weekDay(_ day: PlanWeekDay) -> WeekDay {
        let kind = WeekDayKind(day.state, isToday: day.isToday)
        return WeekDay(
            id: day.id.hashValue, initial: day.initial, kind: kind, accessibilityLabel: day.accessibilityLabel,
            isToday: day.isToday,
            recordedActivitySymbols: day.recordedSports.map(\.symbolName),
            runBadge: day.runBadge.map(WeekRunBadgeKind.init)
        )
    }
}
